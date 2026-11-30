! SPDX-License-Identifier: MIT
program test_rank3_slice_read_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='integer::u,st,i,j,n(2),a(2,2,3)'//nl// &
  'character(3)::prefix(2),scalar'//nl//'real::r(2,2,3)'//nl
 type(program_t)::p
 type(diagnostic_t)::diag
 integer::checks=0,k,e
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)prefix,a(i,j,:)'//nl//'end program')
 k=p%entry_pc
 call check(p%code(k)%op==op_read_external.and.p%code(k)%format_expr==0,'external list opcode')
 call check(.not.allocated(p%code(k)%format).and.size(p%code(k)%items)==2,'two items no format')
 e=p%code(k)%items(1)
 call check(p%expressions(e)%kind==ex_variable.and.p%expressions(e)%typ==ty_character.and. &
  p%expressions(e)%rank==1,'whole CHARACTER prefix')
 e=p%code(k)%items(2)
 call check(p%expressions(e)%kind==ex_section.and.p%expressions(e)%rank==1,'numeric row last')
 call accepted('program p'//nl//decl//'read(unit=u,fmt=*,iostat=st)prefix,r(i+0,j*1,:)'//nl//'end program')
 call accepted('program p'//nl//'integer::u,i,j'//nl//'integer(8)::a(2,2,3)'//nl// &
  'character(1)::prefix(0)'//nl//'read(u,*)prefix,a(i,j,:)'//nl//'end program')
 call accepted('program p'//nl//'integer::u,i,j'//nl//'real(8),allocatable::a(:,:,:)'//nl// &
  'character(1),allocatable::prefix(:)'//nl//'read(u,*)prefix,a(i,j,:)'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'subroutine f(u,a,skip)'//nl// &
  'integer,intent(in)::u,skip'//nl//'real(8),intent(out)::a(:,:,:)'//nl// &
  'character(1),allocatable::prefix(:)'//nl//'integer::i,j'//nl//'allocate(prefix(skip))'//nl// &
  'do j=1,size(a,2)'//nl//'do i=1,size(a,1)'//nl//'read(u,*)prefix,a(i,j,:)'//nl// &
  'end do'//nl//'end do'//nl//'end subroutine'//nl//'end program')
 call accepted('program p'//nl//'contains'//nl//'subroutine f(u,a,prefix,i,j)'//nl// &
  'integer,intent(in)::u,i,j'//nl//'real,intent(out)::a(:,:,:)'//nl// &
  'character(*),intent(out)::prefix(:)'//nl//'read(u,*)prefix,a(i,j,:)'//nl//'end subroutine'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,*)a(i,j,:)'//nl//'end program')
 call check(all(p%expressions(p%code(p%entry_pc)%items(1))%triplet.eqv. &
  [.false.,.false.,.true.]),'final-axis triplet')
 call rejected('program p'//nl//decl//'read(u,*)scalar,a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix(1),a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix(:),a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)(prefix),a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)n,a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)a(i,j,:),prefix'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(i,j,:),scalar'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)a(i,j,:),r(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(i,:,j)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(i,j,1:3)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)prefix,a(i,st,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u+0,*)prefix,a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,"(A)")prefix,a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i,j,a(2,2,3)'//nl//'character(1),pointer::prefix(:)'//nl// &
  'read(u,*)prefix,a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(u,a,prefix,i,j)'//nl// &
  'integer,intent(in)::u,i,j'//nl//'real,intent(out)::a(:,:,:)'//nl// &
  'character(*),intent(in)::prefix(:)'//nl//'read(u,*)prefix,a(i,j,:)'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i,j,a(2,2,3)'//nl//'character(1),parameter::prefix(1)=["x"]'//nl// &
  'read(u,*)prefix,a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f(u,a,prefix,i,j)'//nl// &
  'integer,intent(in)::u,i,j'//nl//'real,intent(out)::a(:,:,:)'//nl// &
  'character(*),intent(out)::prefix(:)'//nl//'read(u,*)prefix,a(i,j,:)'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(:,i,j)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(i,j,::1)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(i,j,1:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(i,j,:3)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(i,:,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*,iostat=st)prefix,a(st,j,:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(i,a(1,1,1),:)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,*)prefix,a(i,f(),:)'//nl//'contains'//nl// &
  'integer function f()'//nl//'f=1'//nl//'end function'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i,j'//nl//'logical::a(2,2,3)'//nl// &
  'read(u,*)a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i,j'//nl//'character(2)::a(2,2,3)'//nl// &
  'read(u,*)a(i,j,:)'//nl//'end program')
 call rejected('program p'//nl//'integer::u,i,j'//nl//'real,pointer::a(:,:,:)'//nl// &
  'read(u,*)a(i,j,:)'//nl//'end program')
 print *,checks,' rank-three final-axis slice parser checks passed'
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
