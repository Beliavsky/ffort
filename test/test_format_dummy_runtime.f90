! SPDX-License-Identifier: MIT
program test_format_dummy_runtime
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p
 type(diagnostic_t)::d
 type(value_t)::v,noargs(0)
 character(:),allocatable::helper,source,arg,text
 character(5)::style
 integer::checks=0,k,mode,f,j,y,m,day,h,minute,second,ios,n
 helper=''
 helper=helper//'function current_time(format,print_seconds) result(str)'//nl
 helper=helper//'character (len=*), intent(in)           :: format ! "iso" or not'//nl
 helper=helper//'logical          , intent(in), optional :: print_seconds'//nl
 helper=helper//'character (len=22) :: str'//nl
 helper=helper//'character (len=2)  :: am_pm'//nl
 helper=helper//'integer            :: ival(8),hour'//nl
 helper=helper//'integer, parameter :: iyear = 1, imonth = 2, iday = 3, ihour = 5, iminute ='// &
 ' 6, isecond = 7'//nl
 helper=helper//'logical            :: print_seconds_'//nl
 helper=helper//'print_seconds_ = .true.'//nl
 helper=helper//'if (present(print_seconds)) print_seconds_ = print_seconds'//nl
 helper=helper//'call date_and_time(values=ival)'//nl
 helper=helper//'if (format == "iso") then'//nl
 helper=helper//'   if (print_seconds_) then'//nl
 helper=helper//'      write (str,"(i4.4,2(''-'',i2.2),1x,i2.2,2('':'',i2.2))") ival([iyear,imon'// &
 'th,iday,ihour,iminute,isecond])'//nl
 helper=helper//'   else'//nl
 helper=helper//'      write (str,"(i4.4,2(''-'',i2.2),1x,i2.2,'':'',i2.2)") ival([iyear,imonth,'// &
 'iday,ihour,iminute])'//nl
 helper=helper//'   end if'//nl
 helper=helper//'else if (format == "24h") then'//nl
 helper=helper//'   if (print_seconds_) then'//nl
 helper=helper//'      write (str,"(2(i2.2,''/''),i4.4,1x,2(i2.2,'':''),i2.2)") ival([imonth,ida'// &
 'y,iyear,ihour,iminute,isecond])'//nl
 helper=helper//'   else'//nl
 helper=helper//'      write (str,"(2(i2.2,''/''),i4.4,1x,i2.2,'':'',i2.2)") ival([imonth,iday,i'// &
 'year,ihour,iminute])'//nl
 helper=helper//'   end if'//nl
 helper=helper//'else if (format == "am_pm") then'//nl
 helper=helper//'   hour = ival(ihour)'//nl
 helper=helper//'   if (hour > 12) then'//nl
 helper=helper//'      hour = hour - 12'//nl
 helper=helper//'      am_pm = "PM"'//nl
 helper=helper//'   else'//nl
 helper=helper//'      am_pm = "AM"'//nl
 helper=helper//'   end if'//nl
 helper=helper//'   if (print_seconds_) then'//nl
 helper=helper//'      write (str,"(2(i2.2,''/''),i4.4,1x,2(i2.2,'':''),i2.2,1x,a)") ival([imont'// &
 'h,iday,iyear]),hour,ival([iminute,isecond]),am_pm'//nl
 helper=helper//'   else'//nl
 helper=helper//'      write (str,"(2(i2.2,''/''),i4.4,1x,i2.2,'':'',i2.2,1x,a)") ival([imonth,i'// &
 'day,iyear]),hour,ival([iminute]),am_pm'//nl
 helper=helper//'   end if'//nl
 helper=helper//'end if'//nl
 helper=helper//'end function current_time'//nl
 do mode=1,3
 select case(mode)
 case(1);style='iso'
 case(2);style='24h'
 case(3);style='am_pm'
 end select
 do k=1,3
 arg="'"//trim(style)//"'"
 if(k==2)arg=arg//',print_seconds=.true.'
 if(k==3)arg=arg//',print_seconds=.false.'
 source='module m'//nl//'contains'//nl//helper// &
 'function sample() result(r)'//nl//'character(22)::r'//nl// &
 'r=current_time('//arg//')'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'end program'
 call compile(source);f=0
 do j=1,p%np
 if(p%procedures(j)%name=='sample')f=j
 enddo
 call execute_program(p,d,procedure_index=f,procedure_value=v,argument_values=noargs)
 call check(d%code==0,'execute exact current_time wrapper')
 call check(v%tag==ty_character.and.allocated(v%s),'CHARACTER time result')
 text=v%s;call check(len(text)==22,'fixed result length22')
 if(mode==1)then
 call check(text(5:5)=='-'.and.text(8:8)=='-','ISO date separators')
 read(text(1:4),*,iostat=ios)y;call check(ios==0,'year digits')
 read(text(6:7),*,iostat=ios)m;call check(ios==0,'month digits')
 read(text(9:10),*,iostat=ios)day;call check(ios==0,'day digits')
 else
 call check(text(3:3)=='/'.and.text(6:6)=='/','US date separators')
 read(text(7:10),*,iostat=ios)y;call check(ios==0,'year digits')
 read(text(1:2),*,iostat=ios)m;call check(ios==0,'month digits')
 read(text(4:5),*,iostat=ios)day;call check(ios==0,'day digits')
 endif
 call check(y>=1.and.m>=1.and.m<=12.and.day>=1.and.day<=31,'calendar fields in range')
 call check(text(11:11)==' '.and.text(14:14)==':','time separators')
 read(text(12:13),*,iostat=ios)h;call check(ios==0,'hour digits')
 read(text(15:16),*,iostat=ios)minute;call check(ios==0,'minute digits')
 call check(h>=0.and.h<=23.and.minute>=0.and.minute<=59,'time fields in range')
 n=16
 if(k/=3)then
 call check(text(17:17)==':','second separator')
 read(text(18:19),*,iostat=ios)second
 call check(ios==0.and.second>=0.and.second<=60,'second range')
 n=19
 endif
 if(mode==3)then
 call check(h<=12,'12-hour helper range including midnight zero')
 call check(text(n+1:n+1)==' ','meridiem separator')
 call check(text(n+2:n+3)=='AM'.or.text(n+2:n+3)=='PM','meridiem suffix')
 n=n+3
 endif
 if(n<22)call check(text(n+1:)=='','unused fixed result padding')
 enddo
 enddo
 source='module m'//nl//'contains'//nl//'integer function sample() result(format)'//nl// &
 'format=7'//nl//'end function'//nl// &
 'integer function other(format)'//nl//'integer,intent(in)::format(:)'//nl// &
 'other=sum(format)'//nl//'end function'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::format(2),x'//nl//'format=[3,4]'//nl// &
 'x=other(format)'//nl//'if(x/=sample())error stop 1'//nl//'end program'
 call compile(source);call execute_program(p,d)
 call check(d%code==0,'FORMAT result dummy and local array remain identifiers')
 print *,'PASS: FORMAT dummy runtime checks:',checks
contains
 subroutine compile(text)
 character(*),intent(in)::text
 d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'parse source')
 call verify_frontend(text,p,d);call check(d%code==0,'bind source')
 end subroutine
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
 print *,'FAIL ',checks,': ',label
 if(allocated(d%message))print *,d%message
 stop 1
 endif
 end subroutine
end program
