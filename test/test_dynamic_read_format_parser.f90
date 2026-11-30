! SPDX-License-Identifier: MIT
program test_dynamic_read_format_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),decl='integer::u,st,i'//nl//'character(8)::fmt,text,lines(2)'//nl
 type(program_t)::p
 type(diagnostic_t)::diag
 integer::checks=0,k
 call accepted('program p'//nl//decl//'read(u,fmt,iostat=st)text'//nl//'end program')
 k=p%entry_pc
 call check(p%code(k)%op==op_read_external.and.p%code(k)%format_expr>0,'external dynamic format descriptor')
 call check(.not.allocated(p%code(k)%format),'no literal format cache')
 call accepted('program p'//nl//decl//'read(unit=u,fmt=fmt,iostat=st)lines(i)'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,fmt)text'//nl//'end program')
 call accepted('program p'//nl//decl//'read(u,"(A)",iostat=st)text'//nl//'end program')
 call check(p%code(p%entry_pc)%format_expr==0,'literal route retained')
 call accepted('program p'//nl//decl//'read(u,*,iostat=st)i'//nl//'end program')
 ! Minimal formatted-only wrapper; not the complete original utility helper.
 call accepted('program p'//nl//'contains'//nl//'subroutine reader(u,strings,fmt)'//nl// &
  'integer,intent(in)::u'//nl//'character(*),allocatable,intent(out)::strings(:)'//nl// &
  'character(*),optional,intent(in)::fmt'//nl//'integer::i,st'//nl//'allocate(strings(2))'//nl// &
  'do i=1,2'//nl//'if(present(fmt))then'//nl//'read(u,fmt,iostat=st)strings(i)'//nl// &
  'end if'//nl//'end do'//nl// &
  'end subroutine'//nl//'end program')
 ! Both formatted and list-directed branches of this helper shape are now supported.
 call accepted('program p'//nl//'contains'//nl//'subroutine reader(u,strings,fmt)'//nl// &
  'integer,intent(in)::u'//nl//'character(*),allocatable,intent(out)::strings(:)'//nl// &
  'character(*),optional,intent(in)::fmt'//nl//'integer::i,st'//nl//'allocate(strings(2))'//nl// &
  'do i=1,2'//nl//'if(present(fmt))then'//nl//'read(u,fmt,iostat=st)strings(i)'//nl// &
  'else'//nl//'read(u,*,iostat=st)strings(i)'//nl//'end if'//nl//'end do'//nl// &
  'end subroutine'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,(fmt),iostat=st)text'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,fmt//"",iostat=st)text'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,trim(fmt),iostat=st)text'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,i,iostat=st)text'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u+0,fmt,iostat=st)text'//nl//'end program')
 call rejected('program p'//nl//decl//'read(text,fmt,iostat=st)i'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,fmt,iostat=st)lines(st)'//nl//'end program')
 call rejected('program p'//nl//decl//'read(u,fmt,iostat=st)(text)'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'subroutine f(u,text,fmt)'//nl// &
  'integer,intent(in)::u'//nl//'character(8),intent(in)::text,fmt'//nl// &
  'read(u,fmt)text'//nl//'end subroutine'//nl//'end program')
 call rejected('program p'//nl//'contains'//nl//'pure subroutine f(u,text,fmt)'//nl// &
  'integer,intent(in)::u'//nl//'character(8),intent(out)::text'//nl//'character(8),intent(in)::fmt'//nl// &
  'read(u,fmt)text'//nl//'end subroutine'//nl//'end program')
 print *,checks,' dynamic READ format parser checks passed'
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
