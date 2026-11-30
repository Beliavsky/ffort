! SPDX-License-Identifier: MIT
program test_list_numeric_element_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='integer::u,st,i,n(2)'//nl//'real::a(2),b(2,2),c(2,2,2)'//nl
 type(program_t)::p
 type(diagnostic_t)::diag
 integer::checks=0,k
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)a(i)'//nl//'end program')
 k=p%entry_pc
 call check(p%code(k)%op==op_read_external.and.p%code(k)%format_expr==0,'list external opcode')
 call check(.not.allocated(p%code(k)%format).and.size(p%code(k)%items)==1,'single item without format')
 call check(p%expressions(p%code(k)%items(1))%kind==ex_element,'element target')
 call accepted('program p'//nl//decl//'read(unit=u,fmt=*,iostat=st)b(i,1)'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,*)c(1,i,2)'//nl//'end program')
 call accepted('program p'//nl//'integer::u,i,st'//nl//'real(8),allocatable::a(:)'//nl// &
  'read(u,*,iostat=st)a(i)'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'subroutine reader(u,a)'//nl// &
  'integer,intent(in)::u'//nl//'real(8),allocatable,intent(out)::a(:)'//nl//'integer::i,st'//nl// &
  'allocate(a(2))'//nl//'do i=1,2'//nl//'read(u,*,iostat=st)a(i)'//nl// &
  'end do'//nl//'end subroutine'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)n(i)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)a(i),a(1)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u+0,*,iostat=st)a(i)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)a(st)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)a(1:2)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)(a(i))'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i,st'//nl//'real,pointer::a(:)'//nl// &
  'read(u,*,iostat=st)a(i)'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(u,a)'//nl// &
  'integer,intent(in)::u'//nl//'real,intent(in)::a(:)'//nl//'read(u,*)a(1)'//nl// &
  'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f(u,a)'//nl// &
  'integer,intent(in)::u'//nl//'real,intent(out)::a(:)'//nl//'read(u,*)a(1)'//nl// &
  'end subroutine'//nl//'end program')
 call accepted('program p'//nl//'integer::u,i,st'//nl//'integer(8)::a(2)'//nl// &
  'read(u,*,iostat=st)a(i+0)'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'integer function f(u)result(r)'//nl// &
  'integer,intent(in)::u'//nl//'real::a(2)'//nl//'read(u,*)a(1)'//nl//'r=1'//nl// &
  'end function'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'subroutine f(u,a,i)'//nl// &
  'integer,intent(in)::u,i'//nl//'integer,intent(out)::a(:)'//nl//'read(u,*)a(i)'//nl// &
  'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i'//nl//'logical::a(2)'//nl// &
  'read(u,*)a(i)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,"(A)")n(i)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)n(n(1))'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)n(f())'//nl//'contains'//nl// &
  'integer function f()'//nl//'f=1'//nl//'end function'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i'//nl//'integer,parameter::a(2)=[1,2]'//nl// &
  'read(u,*)a(i)'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'simple subroutine f(u,a)'//nl// &
  'integer,intent(in)::u'//nl//'real,intent(out)::a(:)'//nl//'read(u,*)a(1)'//nl// &
  'end subroutine'//nl//'end program')
 call accepted('program p'//nl//'integer,parameter::n=10**5'//nl// &
  'integer::u,i'//nl//'real::a(n)'//nl//'read(u,*)a(i)'//nl//'end program')
 call accepted('program p'//nl//'integer,parameter::n=2**3,k=2**2'//nl// &
  'integer::u'//nl//'real::a(n)'//nl//'read(u,*)a(k)'//nl//'end program')
 call rejected('program p'//nl//'integer(8),parameter::n=2_8**63'//nl// &
  'integer::u'//nl//'real::a(n)'//nl//'read(u,*)a(1)'//nl//'end program')
 call rejected('program p'//nl//'integer(8),parameter::k=2_8**63'//nl// &
  'integer::u'//nl//'real::a(2)'//nl//'read(u,*)a(k)'//nl//'end program')
 call accepted('program p'//nl//'integer,parameter::n=0**0'//nl// &
  'integer::u'//nl//'real::a(n)'//nl//'read(u,*)a(1)'//nl//'end program')
 call rejected('program p'//nl//'integer,parameter::n=2**(-1)'//nl// &
  'integer::u'//nl//'real::a(n)'//nl//'read(u,*)a(1)'//nl//'end program')
 call rejected('program p'//nl//'integer,parameter::k=2**(-1)'//nl// &
  'integer::u'//nl//'real::a(2)'//nl//'read(u,*)a(k)'//nl//'end program')
 print *,checks,' list-directed numeric element parser checks passed'
contains
 subroutine accepted(source)
  character(*),intent(in)::source
  call parse_subset(source,p,diag)
  call check(diag%code==0,'accepted source')
 end subroutine
 subroutine rejected(source)
  character(*),intent(in)::source
  call parse_subset(source,p,diag)
  call check(diag%code/=0,'rejected source')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *,'FAIL ',label,' check ',checks
  if(allocated(diag%message))print *,diag%message
  stop 1
 end subroutine
end program
