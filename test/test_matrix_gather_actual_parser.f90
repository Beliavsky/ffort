! SPDX-License-Identifier: MIT
program test_matrix_gather_actual_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0
 call accepted(fixture('integer,intent(in)::v(:,:)','a(:,pack(idx,idx>0))'))
 call accepted(fixture('integer,intent(in)::v(:,:)','a([2,1],:)'))
 call accepted(fixture('integer,intent(in)::v(:,:)','a([2,1],[3,1])'))
 call accepted(fixture('integer,intent(in)::v(:,:)','(a(:,pack(idx,idx>0)))'))
 call accepted(fixture('integer,intent(in),optional::v(:,:)','a(:,idx)'))
 call rejected(fixture('integer,intent(out)::v(:,:)','a(:,idx)'))
 call rejected(fixture('integer,intent(inout)::v(:,:)','a(:,idx)'))
 call rejected(fixture('integer::v(:,:)','a(:,idx)'))
 call rejected(fixture('integer,intent(in),target::v(:,:)','a(:,idx)'))
 call rejected(fixture('integer,intent(in),pointer::v(:,:)','a(:,idx)'))
 call rejected(fixture('integer,intent(in),allocatable::v(:,:)','a(:,idx)'))
 call rejected(fixture('integer,intent(in)::v(2,3)','a(:,idx)'))
 call rejected(fixture('integer(8),intent(in)::v(:,:)','a(:,idx)'))
 call rejected(fixture('real,intent(in)::v(:,:)','a(:,idx)'))
 call rejected(fixture('integer,intent(in)::v(:)','a(:,idx)'))
 call accepted(fixture('integer,intent(in)::v(:,:)','v=a(:,idx)'))
 print *,checks,' matrix gather actual parser checks passed'
contains
 function fixture(decl,actual)result(src)
 character(*),intent(in)::decl,actual
 character(:),allocatable::src
 src='program p'//nl//'integer::a(2,3),idx(3)'//nl//'a=1'//nl//'idx=[3,1,3]'//nl// &
 'call f('//actual//')'//nl//'contains'//nl//'subroutine f(v)'//nl//decl//nl// &
 'end subroutine'//nl//'end program'
 end function
 subroutine accepted(src)
 character(*),intent(in)::src
 call parse_subset(src,p,d);call check(d%code==0,'accepted')
 end subroutine
 subroutine rejected(src)
 character(*),intent(in)::src
 call parse_subset(src,p,d);call check(d%code/=0,'rejected')
 end subroutine
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED ',checks,label
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
