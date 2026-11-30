! SPDX-License-Identifier: MIT
program test_file_exist_parameter_cache
use,intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program
implicit none
type(program_t)::p
type(diagnostic_t)::d
character(*),parameter::nl=new_line('a')
character(:),allocatable::src,init
integer::form,k,j,s,b,e,checks,n
character(16)::name,previous
checks=0
! General supported constant expressions remain valid; no literal-only narrowing.
do form=1,3
 select case(form)
 case(1);init='"a"'
 case(2);init='base'
 case(3);init='trim(base)//""'
 end select
 src='program p'//nl//'character(4),parameter::base="a",file='//init//nl// &
  'logical::tf'//nl//'inquire(file=file,exist=tf)'//nl//'end program'
 do k=0,20
  call parse_subset(src,p,d);call expect(d%code==0,'parse')
  s=0;b=0
  do j=1,p%ns
   if(p%symbols(j)%name=='file')s=j
   if(p%symbols(j)%name=='base')b=j
  enddo
  call expect(s>0.and.b>0,'parameter identity')
  e=p%symbols(s)%initializer_expr
  select case(k)
  case(1);p%symbols(s)%constant_value%s='b   '
  case(2)
   if(form==1)then
    p%expressions(e)%value%s='b'
   else
    p%expressions(p%symbols(b)%initializer_expr)%value%s='b'
   endif
  case(3);p%symbols(s)%constant_value%i=1_int64
  case(4);p%symbols(s)%constant_value%r=1.0
  case(5);p%symbols(s)%constant_value%l=.true.
  case(6);p%symbols(s)%constant_value%real_kind=8
  case(7);p%symbols(s)%constant_values=[value_t(tag=ty_character,s='a')]
  case(8);p%symbols(s)%scope=p%np+1
  case(9)
   p%expressions(e)=expr_t(kind=ex_variable,typ=ty_character,symbol=s,scope=0,character_len=4)
  case(10);p%symbols(s)%initializer_expr=p%ne+1
  case(11);p%symbols(s)%parameter_ready=.false.
  case(12);p%symbols(s)%constant_value%tag=ty_integer
  case(13);p%symbols(s)%constant_value%s='a'
  case(14)
   if(form==1)then
    p%symbols(s)%initializer_expr=0
   else
    p%symbols(b)%constant_value%s='b   '
   endif
  case(15)
   j=b;if(form==1)j=s
   p%symbols(j)%constant_values=[value_t(tag=ty_character,s='a')]
  case(16)
   j=b;if(form==1)j=s
   p%symbols(j)%scope=p%np+1
  case(17);p%expressions(e)%scope=p%np+1
  case(18)
   j=b;if(form==1)j=s
   p%expressions(p%symbols(j)%initializer_expr)%scope=p%np+1
  case(19);p%nm=-1
  case(20);p%nm=size(p%modules)+1
  end select
  if(k==0)then
   call verify_frontend(src,p,d);call expect(d%code==0,'baseline adapter')
  else if(k==1.or.k==2.or.k==9.or.k==10.or.k==14.or.k==17.or.k==18)then
   call verify_frontend(src,p,d);call expect(d%code/=0,'parameter source/cache identity')
  endif
  d=diagnostic_t();call execute_program(p,d,max_steps=10000_int64)
  call expect((d%code==0).eqv.(k==0),'runtime cache proof')
 enddo
enddo
! Numeric literal dependencies through existing constant intrinsics remain usable.
src='program p'//nl//'integer,parameter::n=1'//nl// &
 'character(4),parameter::file=repeat("a",n)'//nl//'logical::tf'//nl// &
 'inquire(file=file,exist=tf)'//nl//'end program'
call parse_subset(src,p,d);call expect(d%code==0,'REPEAT parameter parse')
! Producer baseline rejects this declaration (assignment target differs); runtime-only proof control.
call execute_program(p,d,max_steps=10000_int64);call expect(d%code==0,'REPEAT parameter runtime')
src='program p'//nl//'character(4),parameter::file=char(97)'//nl//'logical::tf'//nl// &
 'inquire(file=file,exist=tf)'//nl//'end program'
call parse_subset(src,p,d);call expect(d%code==0,'CHAR parameter parse')
! Same preexisting producer declaration rejection as REPEAT; runtime-only proof control.
call execute_program(p,d,max_steps=10000_int64);call expect(d%code==0,'CHAR parameter runtime')
! Explicitly bounded FILE constant proof excludes array/subobject dependencies.
src='program p'//nl//'character(2),parameter::base="ab",file=base(:1)'//nl// &
 'logical::tf'//nl//'inquire(file=file,exist=tf)'//nl//'end program'
call parse_subset(src,p,d);call expect(d%code==0,'substring parameter parse')
call execute_program(p,d,max_steps=10000_int64);call expect(d%code/=0,'substring parameter bounded exclusion')
! Imported module aliases retain declaration-time initializer scopes.
src='module m'//nl//'character(4),parameter::base="a",file=trim(base)//""'//nl// &
 'end module'//nl//'program p'//nl//'use m'//nl//'logical::tf'//nl// &
 'inquire(file=file,exist=tf)'//nl//'end program'
call parse_subset(src,p,d);call expect(d%code==0,'module alias parse')
call verify_frontend(src,p,d);call expect(d%code==0,'module alias adapter')
call execute_program(p,d,max_steps=10000_int64);call expect(d%code==0,'module alias runtime')
! Literal/alias depth boundary: root-to-literal paths of 16 and 17 nodes.
do n=14,15
 src='program p'//nl//'character(1),parameter::p0=""'//nl
 do j=1,n
  write(name,'(a,i0)')'p',j
  write(previous,'(a,i0)')'p',j-1
  src=src//'character(1),parameter::'//trim(name)//'='//trim(previous)//nl
 enddo
 src=src//'logical::tf'//nl//'inquire(file='//trim(name)//',exist=tf)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'depth boundary parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'depth boundary adapter')
 call execute_program(p,d,max_steps=100000_int64)
 call expect((d%code==0).eqv.(n==14),'bounded dependency depth')
 call healthy_retry()
enddo
! Shared dependency DAG counts expanded visits, not just unique symbols.
! p5 expands to126 nodes; p6 expands to254, within depth but over128 visits.
do n=5,6
 src='program p'//nl//'character(1),parameter::p0=""'//nl
 do j=1,n
  write(name,'(a,i0)')'p',j
  write(previous,'(a,i0)')'p',j-1
  src=src//'character(1),parameter::'//trim(name)//'='//trim(previous)//'//'//trim(previous)//nl
 enddo
 src=src//'logical::tf'//nl//'inquire(file='//trim(name)//',exist=tf)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'DAG boundary parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'DAG boundary adapter')
 call execute_program(p,d,max_steps=100000_int64)
 call expect((d%code==0).eqv.(n==5),'bounded expanded dependency visits')
 call healthy_retry()
enddo
print '(a,i0)','FILE PARAMETER cache checks: ',checks
contains
subroutine healthy_retry()
 type(program_t)::retry
 type(diagnostic_t)::rd
 call parse_subset('program p'//nl//'character(1),parameter::f=""'//nl// &
  'logical::tf'//nl//'inquire(file=f,exist=tf)'//nl//'if(tf)error stop 1'//nl//'end program',retry,rd)
 call expect(rd%code==0,'retry parse')
 call execute_program(retry,rd,max_steps=10000_int64)
 call expect(rd%code==0,'healthy execution after proof failure')
end subroutine
subroutine expect(condition,label)
 logical,intent(in)::condition
 character(*),intent(in)::label
 checks=checks+1
 if(.not.condition)then
  print *,label,' form=',form,' mutation=',k
  if(allocated(d%message))print *,d%message
  error stop 1
 endif
end subroutine
end program
