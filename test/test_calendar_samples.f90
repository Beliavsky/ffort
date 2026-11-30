! SPDX-License-Identifier: MIT
program test_calendar_samples
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir,only:value_t,ty_integer,ty_character
 use fi_clock,only:calendar_sample_t,calendar_sample_values,sample_calendar
 implicit none
 type(calendar_sample_t)::sample,good
 type(value_t)::strings(3),values(8)
 logical::ok
 integer::checks=0,j,k
 good=calendar_sample_t(date='20000229',time='235960.999',zone='-0330', &
  values=[2000_int64,2_int64,29_int64,-210_int64,23_int64,59_int64,60_int64,999_int64])
 call calendar_sample_values([8,10,5],4,good,strings,values,ok)
 call check(ok,'leap day and leap second accepted')
 call check(strings(1)%s=='20000229'.and.strings(2)%s=='235960.999'.and.strings(3)%s=='-0330','formatted fields')
 call check(all(values%i==good%values).and.all(values%real_kind==4).and.all(values%tag==ty_integer),'kind4 numeric fields')
 call calendar_sample_values([4,0,7],8,good,strings,values,ok)
 call check(ok,'short zero and padded CHARACTER lengths')
 call check(strings(1)%s=='2000'.and.len(strings(2)%s)==0.and.strings(3)%s=='-0330  ','assignment truncation/padding')
 call check(all(values%real_kind==8).and.all(values%i==good%values),'kind8 numeric fields')
 call calendar_sample_values([-1,-1,-1],0,good,strings,values,ok)
 call check(ok.and.all(strings%tag==0).and.all(values%tag==0),'all outputs omitted')
 sample=calendar_sample_t()
 do k=4,8,4
  call calendar_sample_values([8,10,5],k,sample,strings,values,ok)
  call check(ok.and.strings(1)%s==' '.and.strings(2)%s==' '.and.strings(3)%s==' ','unavailable strings')
  if(k==4)then
   call check(all(values%i==-2147483647_int64),'kind4 unavailable sentinel')
  else
   call check(all(values%i==-huge(0_int64)),'kind8 unavailable sentinel')
  endif
 enddo
 sample=good;sample%values(1)=-huge(0_int64);sample%time=' ';sample%zone=' '
 call calendar_sample_values([8,10,5],4,sample,strings,values,ok)
 call check(ok.and.values(1)%i==-2147483647_int64,'independent partial unavailable values')
 do j=1,22
  sample=good
  select case(j)
  case(1);sample%date='19000229';sample%values(1)=1900
  case(2);sample%date='20000431';sample%values(2:3)=[4_int64,31_int64]
  case(3);sample%date='20001301'
  case(4);sample%date='20000001'
  case(5);sample%date='20000100'
  case(6);sample%date='2000x229'
  case(7);sample%time='245960.999'
  case(8);sample%time='236060.999'
  case(9);sample%time='235961.999'
  case(10);sample%time='235960,999'
  case(11);sample%time='235960.xx9'
  case(12);sample%zone='x0330'
  case(13);sample%zone='-0360'
  case(14);sample%zone='+0330'
  case(15);sample%values(2)=13
  case(16);sample%values(4)=6000
  case(17);sample%values(8)=1000
  case(18);sample%values(8)=-1
  case(19);sample%values(1)=huge(0_int64)
  case(20);sample%values(1)=-huge(0_int64)-1_int64
  case(21);sample%values(7)=1
  case(22);sample%date='        ';sample%values(1)=1900
  end select
  call calendar_sample_values([8,10,5],4,sample,strings,values,ok)
  call check(.not.ok,'malformed sample rejected')
  call check(all(strings%tag==0).and.all(values%tag==0),'malformed sample stages no outputs')
 enddo
 call calendar_sample_values([-2,10,5],4,good,strings,values,ok);call check(.not.ok,'invalid omitted length')
 call calendar_sample_values([65537,10,5],4,good,strings,values,ok);call check(.not.ok,'oversize string')
 call calendar_sample_values([8,10,5],2,good,strings,values,ok);call check(.not.ok,'unsupported kind')
 sample=good;sample%zone='+0000';sample%values(4)=0
 call calendar_sample_values([8,10,5],8,sample,strings,values,ok);call check(ok,'UTC')
 sample%zone='-0000'
 call calendar_sample_values([8,10,5],8,sample,strings,values,ok);call check(ok,'negative zero offset')
 ! Live smoke test asserts coherent format only, never a fixed wall-clock value.
 call sample_calendar(sample)
 call calendar_sample_values([8,10,5],4,sample,strings,values,ok);call check(ok,'live single sample validates')
 print *, 'PASS: calendar sample checks:',checks
contains
 subroutine check(condition,label)
  logical,intent(in)::condition
  character(*),intent(in)::label
  checks=checks+1
  if(condition)return
  print *, 'FAIL: ',label,' mutation=',j
  error stop 1
 end subroutine
end program
