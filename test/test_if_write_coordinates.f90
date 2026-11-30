! SPDX-License-Identifier: MIT
program test_if_write_coordinates
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::u=6'//nl// &
 'if(.true.) &'//nl//' write(u,"(i0)")42'//nl// &
 'if(.true.) &'//nl//' write(u,"(i0)")43'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::checks=0,j,k,first,second,a,b,c,root
 character(:),allocatable::binary_source
 call parse_subset(source,p,d);call check(d%code==0,'parse')
 call verify_frontend(source,p,d);call check(d%code==0,'verify physical action')
 first=0;second=0
 do j=1,p%nc
  if(p%code(j)%op/=op_print.or.p%code(j)%a<=0)cycle
  if(first==0)then
   first=j
  else
   second=j
  endif
 enddo
 call check(min(first,second)>0,'two dynamic units')
 a=p%code(first)%a;b=p%code(second)%a
 do k=1,10
  bad=p
  select case(k)
  case(1);bad%expressions(a)%line=bad%expressions(a)%line-1
  case(2);bad%expressions(a)%column=bad%expressions(a)%column+1
  case(3);bad%expressions(a)%line=bad%expressions(b)%line
  case(4);bad%code(first)%a=b
  case(5);bad%code(second)%a=a
  case(6);bad%code(first)%line=bad%code(second)%line
  case(7);bad%expressions(a)%scope=1
  case(8);bad%expressions(a)%rank=1
  case(9);bad%expressions(a)%typ=ty_character
  case(10);bad%expressions(a)%symbol=0
  end select
  d=diagnostic_t();call verify_frontend(source,bad,d)
  call check(d%code/=0,'forged source association rejects')
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'healthy retry')
 call execute_program(p,d);call check(d%code==0,'execute')
 binary_source='program p'//nl//'integer::u=6'//nl// &
 'if(.true.) &'//nl//' write(u+0,"(i0)")42'//nl//'end program'
 d=diagnostic_t();call parse_subset(binary_source,p,d);call check(d%code==0,'parse binary')
 call verify_frontend(binary_source,p,d);call check(d%code==0,'bind binary')
 root=0
 do j=1,p%nc
  if(p%code(j)%op==op_print.and.p%code(j)%a>0)root=p%code(j)%a
 enddo
 call check(root>0,'binary unit')
 a=p%expressions(root)%left;b=p%expressions(root)%right
 do k=1,6
  bad=p
  select case(k)
  case(1);bad%expressions(root)%left=b;bad%expressions(root)%right=a
  case(2);bad%expressions(root)%line=bad%expressions(root)%line-1
  case(3);bad%expressions(a)%column=bad%expressions(b)%column
  case(4);bad%expressions(b)%line=bad%expressions(b)%line-1
  case(5);bad%expressions(root)%column=bad%expressions(a)%column
  case(6);bad%expressions(root)%left=root
  end select
  d=diagnostic_t();call verify_frontend(binary_source,bad,d)
  call check(d%code/=0,'binary source mutation rejects')
 enddo
 print *,'PASS: inline IF WRITE coordinate checks:',checks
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
