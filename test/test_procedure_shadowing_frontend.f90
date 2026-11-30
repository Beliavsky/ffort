! SPDX-License-Identifier: MIT
program test_procedure_shadowing_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a'),source= &
 'module m'//nl//'implicit none'//nl//'contains'//nl// &
 'integer function ivec(x) result(r)'//nl//'integer,intent(in)::x'//nl//'r=x+100'//nl//'end function'//nl// &
 'integer function dummy_shadow(ivec) result(r)'//nl//'integer,intent(in)::ivec(:)'//nl// &
 'r=ivec(1)'//nl//'end function'//nl// &
 'integer function local_shadow() result(r)'//nl//'integer::ivec(2)'//nl// &
 'ivec=[7,8]'//nl//'r=ivec(2)'//nl//'end function'//nl// &
 'integer function scalar_shadow(ivec) result(r)'//nl//'integer,intent(in)::ivec'//nl// &
 'r=ivec+1'//nl//'end function'//nl// &
 'integer function unshadowed() result(r)'//nl//'r=ivec(2)'//nl//'end function'//nl// &
 'end module'//nl//'program main'//nl//'use m'//nl//'integer::a(2),r'//nl// &
 'a=[3,4]'//nl//'r=dummy_shadow(a)'//nl//'if(r/=3)error stop 1'//nl// &
 'r=local_shadow()'//nl//'if(r/=8)error stop 2'//nl// &
 'r=scalar_shadow(5)'//nl//'if(r/=6)error stop 3'//nl// &
 'r=unshadowed()'//nl//'if(r/=102)error stop 4'//nl//'end program'
 character(*),parameter::generic_source= &
 'module gm'//nl//'interface str'//nl//'module procedure convert'//nl//'end interface'//nl//'contains'//nl// &
 'integer function convert(x) result(r)'//nl//'integer,intent(in)::x'//nl//'r=x+20'//nl//'end function'//nl// &
 'integer function result_shadow() result(str)'//nl//'str=6'//nl//'end function'//nl// &
 'integer function array_shadow() result(r)'//nl//'integer::str(2)'//nl//'str=[8,9]'//nl// &
 'r=str(2)'//nl//'end function'//nl// &
 'integer function generic_call() result(r)'//nl//'r=str(1)'//nl//'end function'//nl// &
 'end module'//nl//'program main'//nl//'use gm'//nl//'integer::r'//nl// &
 'r=result_shadow()'//nl//'if(r/=6)error stop 1'//nl// &
 'r=array_shadow()'//nl//'if(r/=9)error stop 2'//nl// &
 'r=generic_call()'//nl//'if(r/=21)error stop 3'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::checks=0,i,k,owner,local_owner,fun,dummy_sym,local_sym,element,callroot,idx
 call parse_subset(source,p,d);call check(d%code==0,'parse host shadow declarations')
 call verify_frontend(source,p,d);call check(d%code==0,'bind local/dummy shadow versus unshadowed call')
 call execute_program(p,d);call check(d%code==0,'execute three shadow forms and host call')
 owner=0;local_owner=0;fun=0;dummy_sym=0;local_sym=0;element=0;callroot=0
 do i=1,p%np
  if(p%procedures(i)%name=='dummy_shadow')owner=i
  if(p%procedures(i)%name=='local_shadow')local_owner=i
  if(p%procedures(i)%name=='ivec')fun=i
 enddo
 do i=1,p%ns
  if(p%symbols(i)%name/='ivec')cycle
  if(p%symbols(i)%scope==owner)dummy_sym=i
  if(p%symbols(i)%scope==local_owner)local_sym=i
 enddo
 do i=1,p%ne
  if(p%expressions(i)%kind==ex_element.and.p%expressions(i)%symbol==dummy_sym)element=i
  if(p%expressions(i)%kind==ex_user_call.and.p%expressions(i)%symbol==fun)callroot=i
 enddo
 call check(min(owner,local_owner,fun,dummy_sym,local_sym,element,callroot)>0,'distinct declaration and call identities')
 idx=p%expressions(element)%left
 do k=1,14
  bad=p
  select case(k)
  case(1);bad%expressions(element)%symbol=local_sym
  case(2);bad%expressions(element)%scope=local_owner
  case(3);bad%symbols(dummy_sym)%scope=local_owner
  case(4);bad%symbols(dummy_sym)%is_dummy=.false.
  case(5);bad%symbols(dummy_sym)%rank=0
  case(6);bad%symbols(dummy_sym)%name='other'
  case(7);bad%expressions(element)%kind=ex_variable
  case(8)
   ! Retain source occurrence and child; replace only array interpretation
   ! with a well-typed same-spelling host function call descriptor.
   bad%expressions(element)=p%expressions(callroot)
   bad%expressions(element)%scope=owner
   bad%expressions(element)%line=p%expressions(element)%line
   bad%expressions(element)%column=p%expressions(element)%column
   bad%expressions(element)%args=[idx]
  case(9);bad%expressions(callroot)%symbol=owner
  case(10);bad%procedures(fun)%name='other'
  case(11);bad%expressions(element)%left=0
  case(12);bad%expressions(element)%typ=ty_real
  case(13);bad%expressions(idx)%value%i=2
  case(14);bad%procedures(owner)%args(1)=local_sym
  end select
  d=diagnostic_t();call verify_frontend(source,bad,d)
  if(k==8)then
   call check(d%code/=0.and.allocated(d%message),'coherent array-to-call forgery rejected')
   if(index(d%message,'function call shape differs')==0)error stop 'wrong array-to-call rejection'
  else
   call check(d%code/=0,'forged binding or declaration rejected')
  endif
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'healthy binding retry')
 call parse_subset(generic_source,p,d);call check(d%code==0,'parse host generic shadow')
 call verify_frontend(generic_source,p,d);call check(d%code==0,'bind generic result/array shadows and call')
 call execute_program(p,d);call check(d%code==0,'execute generic shadows and unshadowed generic')
 element=0;callroot=0
 do i=1,p%ne
  if(p%expressions(i)%kind==ex_element)element=i
  if(p%expressions(i)%kind==ex_user_call.and.p%expressions(i)%generic_id>0)callroot=i
 enddo
 call check(element>0.and.callroot>0,'distinct generic and array identities')
 do k=1,4
  bad=p
  select case(k)
  case(1)
   bad%expressions(element)=p%expressions(callroot)
   bad%expressions(element)%scope=p%expressions(element)%scope
   bad%expressions(element)%line=p%expressions(element)%line
   bad%expressions(element)%column=p%expressions(element)%column
   bad%expressions(element)%args=[p%expressions(element)%left]
  case(2);bad%expressions(callroot)%generic_id=0
  case(3);bad%expressions(callroot)%generic_id=p%ng+1
  case(4);bad%generics(p%expressions(callroot)%generic_id)%name='other'
  end select
  d=diagnostic_t();call verify_frontend(generic_source,bad,d)
  call check(d%code/=0,'generic source binding forgery rejected')
 enddo
 d=diagnostic_t();call verify_frontend(generic_source,p,d);call check(d%code==0,'healthy generic retry')
 print *, 'PASS: procedure shadowing frontend checks:',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *, 'check',checks,'mutation',k,trim(label)
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
