! SPDX-License-Identifier: MIT
program test_function_print
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,healthy
 type(diagnostic_t)::d
 character(:),allocatable::source
 integer::checks=0,pc,owner,j,k
 call compile(function_source('x=f()','print *, 41'))
 call execute_program(p,d)
 call expect(d%code==0,'ordinary function PRINT executes in assignment')
 healthy=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_print)pc=j
 enddo
 call expect(pc>0,'function stdout instruction located')
 owner=p%code(pc)%scope
 call expect(owner>0.and..not.p%procedures(owner)%is_subroutine,'ordinary function owner')
 do k=1,15
  q=p
  select case(k)
  case(1);q%procedures(owner)%is_pure=.true.
  case(2);q%procedures(owner)%is_simple=.true.
  case(3);q%code(pc)%a=q%code(pc)%items(1)
  case(4);q%code(pc)%symbol=q%ns+1
  case(5);q%code(pc)%b=1
  case(6);q%code(pc)%c=1
  case(7);q%code(pc)%d=1
  case(8);q%code(pc)%target=1
  case(9);q%code(pc)%component=1
  case(10);q%code(pc)%generic_id=1
  case(11);q%code(pc)%third=1
  case(12);q%code(pc)%construct_name='forged'
  case(13);deallocate(q%code(pc)%items)
  case(14);q%code(pc)%items=[q%ne+1]
  case(15);q%expressions(q%code(pc)%items(1))%scope=q%np+1
  end select
  d=diagnostic_t();call verify_frontend(source,q,d)
  call expect(d%code/=0,'forged function stdout rejected by adapter')
  d=diagnostic_t();call execute_program(q,d)
  call expect(d%code/=0,'forged function stdout rejected at runtime')
 enddo
 call compile(function_source('x=f()','write(*,"(i0)")42'))
 call execute_program(p,d)
 call expect(d%code==0,'ordinary function static stdout WRITE executes')
 call compile('program p'//nl//'integer::x'//nl//'x=f()'//nl//'contains'//nl// &
  'integer function f()result(r)'//nl//'use iso_fortran_env,only:output_unit'//nl// &
  'write(output_unit,"(i0)")43'//nl//'r=7'//nl//'end function'//nl//'end program')
 call execute_program(p,d)
 call expect(d%code==0,'ordinary function static OUTPUT_UNIT executes')
 call compile(helper_source('x=f()'))
 call execute_program(p,d)
 call expect(d%code==0,'ordinary function indirectly prints through helper')
 ! Forged PURE/SIMPLE caller must not reach a printing helper.
 owner=0
 do j=1,p%np
  if(.not.p%procedures(j)%is_subroutine)owner=j
 enddo
 call expect(owner>0,'helper caller found')
 do k=1,2
  q=p
  if(k==1)q%procedures(owner)%is_pure=.true.
  if(k==2)q%procedures(owner)%is_simple=.true.
  d=diagnostic_t();call verify_frontend(source,q,d)
  call expect(d%code/=0,'forged pure helper chain rejected by adapter')
  d=diagnostic_t();call execute_program(q,d)
  call expect(d%code/=0,'forged pure helper chain rejected at runtime')
 enddo
 call compile(function_source('print *, f()','print *, 99'))
 call recursive_reject('direct function recursive stdout')
 call compile(helper_source('print *, f()'))
 call recursive_reject('indirect helper recursive stdout')
 call compile(function_source('write(*,"(i0)")f()','print *, 99'))
 call recursive_reject('static WRITE recursive stdout')
 call reject_source('program p'//nl//'contains'//nl//'pure integer function f()result(r)'//nl// &
  'print *,1'//nl//'r=1'//nl//'end function'//nl//'end program','PURE direct output')
 call reject_source('program p'//nl//'contains'//nl//'simple integer function f()result(r)'//nl// &
  'print *,1'//nl//'r=1'//nl//'end function'//nl//'end program','SIMPLE direct output')
 call accept_source(function_source('x=f()','write(6,"(i0)")1'),'dynamic-unit WRITE is admitted')
 call reject_source('module m'//nl//'integer::state'//nl//'contains'//nl// &
  'integer function f()result(r)'//nl//'state=1'//nl//'print *,1'//nl//'r=1'//nl// &
  'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'integer::x'//nl// &
  'x=f()'//nl//'end program','module mutation still excluded')
 d=diagnostic_t();call execute_program(healthy,d)
 call expect(d%code==0,'healthy retry after recursive output errors')
 print *, 'PASS: ordinary function stdout native checks:',checks
contains
 function function_source(main,output)result(text)
 character(*),intent(in)::main,output
 character(:),allocatable::text
 text='program p'//nl//'integer::x'//nl//main//nl//'contains'//nl// &
  'integer function f()result(r)'//nl//output//nl//'r=7'//nl//'end function'//nl//'end program'
 end function
 function helper_source(main)result(text)
 character(*),intent(in)::main
 character(:),allocatable::text
 text='program p'//nl//'integer::x'//nl//main//nl//'contains'//nl// &
  'integer function f()result(r)'//nl//'call emit()'//nl//'r=7'//nl//'end function'//nl// &
  'subroutine emit()'//nl//'print *,44'//nl//'end subroutine'//nl//'end program'
 end function
 subroutine compile(text)
 character(*),intent(in)::text
 source=text;d=diagnostic_t();call parse_subset(source,p,d)
 call expect(d%code==0,'parse function stdout fixture')
 call verify_frontend(source,p,d)
 call expect(d%code==0,'verify function stdout fixture')
 end subroutine
 subroutine recursive_reject(label)
 character(*),intent(in)::label
 d=diagnostic_t();call execute_program(p,d)
 call expect(d%code/=0,label)
 call expect(allocated(d%message),label//' diagnostic exists')
 call expect(index(d%message,'recursive I/O')>0,label//' diagnostic')
 end subroutine
 subroutine accept_source(text,label)
 character(*),intent(in)::text,label
 d=diagnostic_t();call parse_subset(text,q,d)
 call expect(d%code==0,label)
 end subroutine
 subroutine reject_source(text,label)
 character(*),intent(in)::text,label
 d=diagnostic_t();call parse_subset(text,q,d)
 call expect(d%code/=0,label)
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *, 'FAILED: ',label,' mutation=',k
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
