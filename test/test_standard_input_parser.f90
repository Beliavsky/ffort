! SPDX-License-Identifier: MIT
program test_standard_input_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a'),head='program p'//nl//'character(8)::text,fmt'//nl//'integer::u,s'//nl
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0,i
 call accept(head//'read(*,"(a) ",iostat=s)text'//nl//'end program')
 i=p%entry_pc
 call check(p%code(i)%op==op_read_external.and.p%code(i)%a==0,'explicit star discriminator')
 call check(p%code(i)%b>0.and.size(p%code(i)%items)==1,'status and item roles')
 call accept(head//'read(unit=*,fmt="(A)")text'//nl//'end program')
 call accept(head//'read(u,"(A)")text'//nl//'end program')
 call check(p%code(p%entry_pc)%a>0,'numeric unit preserved')
 call accept(head//'read(*,*)text'//nl//'end program')
 call reject(head//'read(*,fmt)text'//nl//'end program')
 call reject(head//'read(*,"(A)")text,text'//nl//'end program')
 call reject(head//'read(*,"(A)")s'//nl//'end program')
 call reject(head//'read(*,"(I3)")text'//nl//'end program')
 call reject('program p'//nl//'character(8)::a(2)'//nl//'read(*,"(A)")a(1)'//nl//'end program')
 call reject(head//'read(*,"(A)",end=10)text'//nl//'end program')
 call accept(head//'read(5,"(A)")text'//nl//'end program')
 call check(p%code(p%entry_pc)%a>0,'literal unit 5 does not use standard input')
 call accept('program p'//nl//'contains'//nl//'integer function f()'//nl//'character(8)::t'//nl// &
 'read(*,"(A)")t'//nl//'f=1'//nl//'end function'//nl//'end program')
 call reject('program p'//nl//'contains'//nl//'pure subroutine f(t)'//nl// &
 'character(8),intent(out)::t'//nl//'read(*,"(A)")t'//nl//'end subroutine'//nl//'end program')
 call reject('program p'//nl//'contains'//nl//'simple subroutine f(t)'//nl// &
 'character(8),intent(out)::t'//nl//'read(*,"(A)")t'//nl//'end subroutine'//nl//'end program')
 print *,checks,' standard-input parser checks passed'
contains
 subroutine accept(src)
 character(*),intent(in)::src
 call parse_subset(src,p,d);call check(d%code==0,'accepted')
 end subroutine
 subroutine reject(src)
 character(*),intent(in)::src
 call parse_subset(src,p,d);call check(d%code/=0,'rejected')
 end subroutine
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED ',checks,' ',label
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
