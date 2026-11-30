! SPDX-License-Identifier: MIT
program test_internal_substring_read_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='character(100)::text'//nl//'integer::i,j,st,n,a(3)'//nl
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0,k
 call accepted(src('read(text(i:j),*,iostat=st)n'))
 k=p%entry_pc
 call check(p%code(k)%op==op_read_internal,'internal opcode')
 call check(p%expressions(p%code(k)%a)%kind==ex_substring,'substring root')
 call accepted(src('read(unit=text(i+0:j-1),fmt=*,iostat=st)n'))
 call accepted(src('read(text(:j),*)n'))
 call accepted(src('read(text(i:),*)n'))
 call accepted(src('read(text(:),*)n'))
 call accepted(src('read(text(1:20),*)a'))
 call accepted(src('read(text(i:j),*,iostat=st)a(1:2)'))
 call rejected(src('read((text(i:j)),*)n'))
 call rejected(src('read(text(i:j)//" ",*)n'))
 call rejected(src('read(text(st:j),*,iostat=st)n'))
 call rejected(src('read(text(i:st),*,iostat=st)n'))
 call rejected(src('read(text(n:j),*)n'))
 call rejected(src('read(text(i:j),*)text'))
 call rejected(src('read(text(i:j),*)n,n'))
 call rejected(src('read(text(i:j),"(i0)")n'))
 call rejected(src('read(text(i:j),*)a(1)'))
 call rejected('program p'//nl//decl//'read(text(f():j),*)n'//nl//'contains'//nl// &
  'integer function f()'//nl//'f=1'//nl//'end function'//nl//'end program')
 call rejected('program p'//nl//'character(10)::text(2)'//nl//'integer::n'//nl// &
  'read(text(1)(1:3),*)n'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'pure integer function f(text,i,j)result(n)'//nl// &
  'character(100),intent(in)::text'//nl//'integer,intent(in)::i,j'//nl// &
  'read(text(i:j),*)n'//nl//'end function'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'integer function f(text,i,j)result(n)'//nl// &
  'character(100),intent(in)::text'//nl//'integer,intent(in)::i,j'//nl// &
  'read(text(i:j),*)n'//nl//'end function'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'subroutine f(text,i,j,n)'//nl// &
  'character(*),intent(in)::text'//nl//'integer,intent(in)::i,j'//nl// &
  'integer,intent(out)::n'//nl//'read(text(i:j),*)n'//nl//'end subroutine'//nl//'end program')
 call accepted('program p'//nl//'character(20)::text'//nl//'integer,parameter::lo=1,hi=4'//nl// &
  'integer::n'//nl//'read(text(lo:hi),*)n'//nl//'end program')
 call rejected('program p'//nl//'character(20),parameter::text="1"'//nl//'integer::n'//nl// &
  'read(text(1:2),*)n'//nl//'end program')
 call rejected('program p'//nl//'character(:),allocatable::text'//nl//'integer::n'//nl// &
  'read(text(1:2),*)n'//nl//'end program')
 call rejected('program p'//nl//'character(20),pointer::text'//nl//'integer::n'//nl// &
  'read(text(1:2),*)n'//nl//'end program')
 call rejected(src('read(text(abs(i):j),*)n'))
 call rejected('program p'//nl//'contains'//nl//'subroutine f(text,n)'//nl// &
  'character(*),intent(in),optional::text'//nl//'integer,intent(out)::n'//nl// &
  'read(text(1:2),*)n'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(k,n)'//nl// &
  'integer,intent(in)::k'//nl//'integer,intent(out)::n'//nl//'character(k)::text'//nl// &
  'read(text(1:2),*)n'//nl//'end subroutine'//nl//'end program')
 print *,checks,' internal substring READ parser checks passed'
contains
 function src(body)result(s)
  character(*),intent(in)::body
  character(:),allocatable::s
  s='program p'//nl//decl//body//nl//'end program'
 end function
 subroutine accepted(s)
  character(*),intent(in)::s
  call parse_subset(s,p,d)
  call check(d%code==0,'accepted')
 end subroutine
 subroutine rejected(s)
  character(*),intent(in)::s
  call parse_subset(s,p,d)
  call check(d%code/=0,'rejected')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *,'FAIL ',label,' check',checks
  if(allocated(d%message))print *,d%message
  stop 1
 end subroutine
end program
