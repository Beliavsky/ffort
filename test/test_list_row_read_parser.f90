! SPDX-License-Identifier: MIT
program test_list_row_read_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='integer::u,st,i,a(2,3)'//nl//'real::r(2,3)'//nl
 type(program_t)::p
 type(diagnostic_t)::diag
 integer::checks=0,k,e
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)a(i,:)'//nl//'end program')
 k=p%entry_pc;e=p%code(k)%items(1)
 call check(p%code(k)%op==op_read_external.and.p%code(k)%format_expr==0,'external list opcode')
 call check(.not.allocated(p%code(k)%format).and.size(p%code(k)%items)==1,'one item no format')
 call check(p%expressions(e)%kind==ex_section.and.p%expressions(e)%rank==1,'rank-one section target')
 call check(all(p%expressions(e)%triplet.eqv.[.false.,.true.,.false.]),'row section axes')
 call check(p%expressions(e)%left>0.and.p%expressions(e)%left2==0.and.p%expressions(e)%right2==0,'bare second-axis colon')
 call accepted('program p'//nl//decl//'read(unit=u,fmt=*,iostat=st)r(i+0,:)'//nl//'end program')
 call accepted('program p'//nl//'integer::u'//nl//'integer(8)::a(2,3)'//nl//'read(u,*)a(1,:)'//nl//'end program')
 call accepted('program p'//nl//'integer::u'//nl//'real(8)::a(2,3)'//nl//'read(u,*)a(1,:)'//nl//'end program')
 call accepted('program p'//nl//'integer::u,i'//nl//'real(8),allocatable::a(:,:)'//nl// &
  'read(u,*)a(i,:)'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'subroutine reader(u,a)'//nl// &
  'integer,intent(in)::u'//nl//'real(8),allocatable,intent(out)::a(:,:)'//nl//'integer::i,n,m'//nl// &
  'read(u,*)n,m'//nl//'allocate(a(n,m))'//nl//'do i=1,n'//nl//'read(u,*)a(i,:)'//nl// &
  'end do'//nl//'end subroutine'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'subroutine f(u,a,i)'//nl// &
  'integer,intent(in)::u,i'//nl//'real,intent(out)::a(:,:)'//nl// &
  'read(u,*)a(i,:)'//nl//'end subroutine'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)a(:,i)'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)a(i,1:3)'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)a(i,::1)'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)a(i,:),r(i,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)a(st,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u+0,*,iostat=st)a(i,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)(a(i,:))'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,"(i0)",iostat=st)a(i,:)'//nl//'end program')
 call accepted('program p'//nl//'integer::u,i'//nl//'character(8)::a(2,3)'//nl// &
  'read(u,*)a(i,:)'//nl//'end program')
 call accepted('program p'//nl//'integer::u,i'//nl//'logical::a(2,3)'//nl// &
  'read(u,*)a(i,:)'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i'//nl//'real,pointer::a(:,:)'//nl// &
  'read(u,*)a(i,:)'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(u,a,i)'//nl// &
  'integer,intent(in)::u,i'//nl//'real,intent(in)::a(:,:)'//nl//'read(u,*)a(i,:)'//nl// &
  'end subroutine'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)a(f(),:)'//nl//'contains'//nl// &
  'integer function f()'//nl//'f=1'//nl//'end function'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f(u,a,i)'//nl// &
  'integer,intent(in)::u,i'//nl//'real,intent(out)::a(:,:)'//nl//'read(u,*)a(i,:)'//nl// &
  'end subroutine'//nl//'end program')
 print *,checks,' list-directed numeric row parser checks passed'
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
