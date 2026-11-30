! SPDX-License-Identifier: MIT
program test_output_implied_coordinates
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::i,j'//nl// &
 'print *, &'//nl//' (i,i=1,2), &'//nl//' (j,j=3,4)'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::checks=0,j,k,a,b,pc
 call parse_subset(source,p,d);call check(d%code==0,'parse')
 call verify_frontend(source,p,d);call check(d%code==0,'verify separate physical loop lines')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_print)pc=j
 enddo
 call check(pc>0,'output owner')
 a=p%code(pc)%items(1);b=p%code(pc)%items(2)
 call check(p%expressions(a)%kind==ex_output_do.and.p%expressions(b)%kind==ex_output_do,'two loops')
 call check(p%expressions(a)%line==4.and.p%expressions(b)%line==5,'physical source lines')
 do k=1,12
  bad=p
  select case(k)
  case(1);bad%expressions(a)%line=3
  case(2);bad%expressions(a)%column=bad%expressions(a)%column+1
  case(3);bad%expressions(a)%line=bad%expressions(b)%line
  case(4);bad%code(pc)%items(1)=b
  case(5);bad%code(pc)%items(2)=a
  case(6);bad%expressions(a)%symbol=bad%expressions(b)%symbol
  case(7);bad%expressions(a)%scope=1
  case(8);bad%expressions(a)%left=bad%expressions(b)%left
  case(9);bad%expressions(a)%right=bad%expressions(b)%right
  case(10);bad%expressions(a)%args=bad%expressions(b)%args
  case(11);bad%expressions(a)%stride=bad%expressions(a)%left
  case(12);bad%expressions(a)%args=[a]
  end select
  d=diagnostic_t();call verify_frontend(source,bad,d)
  call check(d%code/=0,'forged loop source or descriptor rejects')
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'healthy retry')
 call execute_program(p,d);call check(d%code==0,'execute')
 print *,'PASS: output implied-DO coordinate checks:',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAIL',checks,trim(label)
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
