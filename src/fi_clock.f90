! SPDX-License-Identifier: MIT
! Read-only host clocks plus a deterministic sample-to-values boundary.
! Ordinary execution always calls sample_processor_clock. Tests may construct
! samples directly, but no clock injection is exposed through execution or CLI.
module fi_clock
    use, intrinsic :: iso_fortran_env, only:int64,real32,real64
    use, intrinsic :: ieee_arithmetic, only:ieee_is_finite
    use fi_ir, only:value_t,ty_integer,ty_real,ty_character
    implicit none
    private
    public :: clock_sample_t, timing_request_kind, sample_processor_clock, timing_sample_values
    public :: calendar_sample_t, sample_calendar, calendar_sample_values
    type :: calendar_sample_t
        character(8)::date=" "
        character(10)::time=" "
        character(5)::zone=" "
        integer(int64)::values(8)=-huge(0_int64)
    end type
    type :: clock_sample_t
        integer(int64)::count=0_int64,rate=0_int64,maximum=0_int64
        real(real64)::cpu=0.0_real64
    end type
contains
    integer function timing_request_kind(mode,types,kinds) result(clock_kind)
        integer,intent(in)::mode,types(3),kinds(3)
        integer::j,integer_kind
        clock_kind=0;integer_kind=0
        if(mode==2)then
            if(types(1)/=ty_real.or.(kinds(1)/=4.and.kinds(1)/=8))return
            if(any(types(2:)/=0).or.any(kinds(2:)/=0))return
            clock_kind=kinds(1);return
        end if
        if(mode/=1)return
        do j=1,3
            if(types(j)==0)then
                if(kinds(j)/=0)return
                cycle
            end if
            if(kinds(j)/=4.and.kinds(j)/=8)return
            if(j==2)then
                if(types(j)/=ty_integer.and.types(j)/=ty_real)return
            else
                if(types(j)/=ty_integer)return
            end if
            if(types(j)==ty_integer)then
                if(integer_kind/=0.and.integer_kind/=kinds(j))return
                integer_kind=kinds(j)
            end if
        end do
        ! Documented processor selection, matching GNU's bounded kind4/8
        ! behavior: a present lower-kind REAL rate also selects the kind4 clock.
        clock_kind=8
        if(all(types==0).or.any(kinds==4))clock_kind=4
    end function
    subroutine sample_processor_clock(mode,clock_kind,sample,ok)
        integer,intent(in)::mode,clock_kind
        type(clock_sample_t),intent(out)::sample
        logical,intent(out)::ok
        integer::c4,r4,m4
        integer(int64)::c8,r8,m8
        real(real32)::cpu4
        real(real64)::cpu8
        sample=clock_sample_t();ok=.false.
        if(clock_kind/=4.and.clock_kind/=8)return
        select case(mode)
        case(1)
            if(clock_kind==4)then
                call system_clock(c4,r4,m4)
                sample%count=int(c4,int64);sample%rate=int(r4,int64);sample%maximum=int(m4,int64)
            else
                call system_clock(c8,r8,m8)
                sample%count=c8;sample%rate=r8;sample%maximum=m8
            end if
        case(2)
            if(clock_kind==4)then
                call cpu_time(cpu4);sample%cpu=real(cpu4,real64)
            else
                call cpu_time(cpu8);sample%cpu=cpu8
            end if
        case default
            return
        end select
        ok=.true.
    end subroutine
    subroutine timing_sample_values(mode,types,kinds,sample,values,ok)
        integer,intent(in)::mode,types(3),kinds(3)
        type(clock_sample_t),intent(in)::sample
        type(value_t),intent(out)::values(3)
        logical,intent(out)::ok
        integer::clock_kind,j
        integer(int64)::limit,n,output_limit
        real(real64)::r
        logical::unavailable
        values=value_t();ok=.false.
        clock_kind=timing_request_kind(mode,types,kinds)
        if(clock_kind==0)return
        if(.not.ieee_is_finite(sample%cpu))return
        if(mode==2)then
            if(sample%count/=0.or.sample%rate/=0.or.sample%maximum/=0)return
            r=sample%cpu
            if(clock_kind==4)then
                if(r>real(huge(0.0_real32),real64).or.r< -real(huge(0.0_real32),real64))return
                r=real(real(r,real32),real64)
                if(sample%cpu<0.0_real64.and.r>=0.0_real64)return
            end if
            if(.not.ieee_is_finite(r))return
            values(1)=value_t(tag=ty_real,real_kind=clock_kind,r=r);ok=.true.;return
        end if
        if(sample%cpu/=0.0_real64)return
        limit=huge(0_int64)
        if(clock_kind==4)limit=2147483647_int64
        unavailable=sample%rate==0.and.sample%maximum==0.and.sample%count==-limit
        if(.not.unavailable)then
            if(sample%rate<1.or.sample%rate>limit.or.sample%maximum<0.or.sample%maximum>limit.or. &
               sample%count<0.or.sample%count>sample%maximum)return
        end if
        do j=1,3
            if(types(j)==0)cycle
            select case(j)
            case(1)
                n=sample%count
                if(unavailable)then
                    output_limit=huge(0_int64)
                    if(kinds(j)==4)output_limit=2147483647_int64
                    n=-output_limit
                end if
            case(2);n=sample%rate
            case(3);n=sample%maximum
            end select
            if(types(j)==ty_integer)then
                output_limit=huge(0_int64)
                if(kinds(j)==4)output_limit=2147483647_int64
                if(n< -output_limit.or.n>output_limit)return
                values(j)=value_t(tag=ty_integer,real_kind=kinds(j),i=n)
            else
                r=real(n,real64)
                if(kinds(j)==4)r=real(real(n,real32),real64)
                if(.not.ieee_is_finite(r))return
                values(j)=value_t(tag=ty_real,real_kind=kinds(j),r=r)
            end if
        end do
        ok=.true.
    end subroutine
    ! A single native inquiry supplies one coherent calendar snapshot. The
    ! canonical unavailable marker is independent of the caller's INTEGER kind.
    subroutine sample_calendar(sample)
        type(calendar_sample_t),intent(out)::sample
        integer::native(8),j
        sample=calendar_sample_t()
        call date_and_time(sample%date,sample%time,sample%zone,native)
        do j=1,8
            if(native(j)==-huge(0))then
                sample%values(j)=-huge(0_int64)
            else
                sample%values(j)=int(native(j),int64)
            end if
        end do
    end subroutine
    subroutine calendar_sample_values(lengths,values_kind,sample,strings,values,ok)
        integer,intent(in)::lengths(3),values_kind
        type(calendar_sample_t),intent(in)::sample
        type(value_t),intent(out)::strings(3),values(8)
        logical,intent(out)::ok
        integer::j,y,m,d,h,n,s,ms,z,zh,zm
        integer(int64)::v,limit
        integer(int64),parameter::missing=-huge(0_int64)
        integer,parameter::low(8)=[0,1,1,-5999,0,0,0,0],high(8)=[9999,12,31,5999,23,59,60,999]
        character(:),allocatable::raw
        strings=value_t();values=value_t();ok=.false.
        if(any(lengths< -1).or.any(lengths>65536))return
        if(values_kind/=0.and.values_kind/=4.and.values_kind/=8)return
        do j=1,8
            v=sample%values(j)
            if(v==missing)cycle
            if(v<int(low(j),int64).or.v>int(high(j),int64))return
        end do
        if(all(sample%values(1:3)/=missing))then
            if(.not.calendar_date_valid(int(sample%values(1)),int(sample%values(2)),int(sample%values(3))))return
        else if(sample%values(2)/=missing.and.sample%values(3)/=missing)then
            ! Unknown year permits February 29, but never April 31.
            if(.not.calendar_date_valid(2000,int(sample%values(2)),int(sample%values(3))))return
        end if
        if(sample%date/=' ')then
            if(.not.calendar_digits(sample%date))return
            read(sample%date(1:4),'(i4)')y
            read(sample%date(5:6),'(i2)')m
            read(sample%date(7:8),'(i2)')d
            if(.not.calendar_date_valid(y,m,d))return
            if(.not.agrees(1,y).or..not.agrees(2,m).or..not.agrees(3,d))return
        end if
        if(sample%time/=' ')then
            if(sample%time(7:7)/='.')return
            if(.not.calendar_digits(sample%time(:6)).or..not.calendar_digits(sample%time(8:)))return
            read(sample%time(1:2),'(i2)')h
            read(sample%time(3:4),'(i2)')n
            read(sample%time(5:6),'(i2)')s
            read(sample%time(8:10),'(i3)')ms
            if(h>23.or.n>59.or.s>60)return
            if(.not.agrees(5,h).or..not.agrees(6,n).or..not.agrees(7,s).or..not.agrees(8,ms))return
        end if
        if(sample%zone/=' ')then
            if(sample%zone(1:1)/='+'.and.sample%zone(1:1)/='-')return
            if(.not.calendar_digits(sample%zone(2:)))return
            read(sample%zone(2:3),'(i2)')zh
            read(sample%zone(4:5),'(i2)')zm
            if(zm>59)return
            z=60*zh+zm
            if(sample%zone(1:1)=='-')z=-z
            if(.not.agrees(4,z))return
        end if
        ! Only after validating the complete snapshot construct caller outputs.
        do j=1,3
            if(lengths(j)<0)cycle
            select case(j)
            case(1);raw=sample%date
            case(2);raw=sample%time
            case(3);raw=sample%zone
            end select
            strings(j)=value_t(tag=ty_character,s=raw(:min(len(raw),lengths(j)))// &
                repeat(' ',max(0,lengths(j)-len(raw))))
        end do
        if(values_kind/=0)then
            limit=huge(0_int64)
            if(values_kind==4)limit=2147483647_int64
            do j=1,8
                v=sample%values(j)
                if(v==missing)v=-limit
                values(j)=value_t(tag=ty_integer,real_kind=values_kind,i=v)
            end do
        end if
        ok=.true.
    contains
        logical function agrees(slot,number) result(same)
            integer,intent(in)::slot,number
            same=sample%values(slot)==missing.or.sample%values(slot)==int(number,int64)
        end function
    end subroutine
    logical function calendar_digits(text) result(ok)
        character(*),intent(in)::text
        integer::j,k
        ok=.false.
        do j=1,len(text)
            k=iachar(text(j:j))
            if(k<iachar('0').or.k>iachar('9'))return
        end do
        ok=.true.
    end function
    logical function calendar_date_valid(year,month,day) result(ok)
        integer,intent(in)::year,month,day
        integer,parameter::days(12)=[31,28,31,30,31,30,31,31,30,31,30,31]
        integer::maximum
        ok=.false.
        if(year<0.or.year>9999.or.month<1.or.month>12.or.day<1)return
        maximum=days(month)
        if(month==2.and.modulo(year,4)==0)then
            if(modulo(year,100)/=0.or.modulo(year,400)==0)maximum=29
        end if
        ok=day<=maximum
    end function
end module
