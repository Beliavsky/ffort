! SPDX-License-Identifier: MIT
program test_internal_substring_read_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a'),source='program p'//nl// &
 'character(8)::text'//nl//'integer::lo,hi,n,s,m'//nl//'text=" 12 34  "'//nl// &
 'lo=2'//nl//'hi=3'//nl//'read(text(lo+0:hi),*,iostat=s)n'//nl// &
 'if(s/=0.or.n/=12)error stop 1'//nl//'read(text(5:6),*)m'//nl// &
 'if(m/=34)error stop 2'//nl//'end program'
 type(program_t)::p,bad,good
 type(diagnostic_t)::d
 integer::checks=0,j,k,pc,pc2,root,root2,idx,leaf
 call parse_subset(source,p,d);call check(d%code==0,'parse')
 call verify_frontend(source,p,d);call check(d%code==0,'bind')
 call execute_program(p,d);call check(d%code==0,'snapshot substring reads')
 good=p;pc=0;pc2=0
 do j=1,p%nc
 if(p%code(j)%op/=op_read_internal)cycle
 if(pc==0)then
 pc=j
 else
 pc2=j
 endif
 enddo
 call check(min(pc,pc2)>0,'two source occurrences')
 root=p%code(pc)%a;root2=p%code(pc2)%a;idx=p%expressions(root)%left;leaf=p%expressions(idx)%left
 do k=1,24
 bad=p
 select case(k)
 case(1);bad%code(pc)%a=root2
 case(2);bad%expressions(root)%left=bad%expressions(root2)%left
 case(3);bad%expressions(root)%right=bad%expressions(root2)%right
 case(4);bad%expressions(root)%left=0
 case(5);bad%expressions(root)%right=0
 case(6);bad%expressions(root)%column=1
 case(7);bad%expressions(root)%line=bad%expressions(root2)%line
 case(8);bad%expressions(idx)%column=bad%expressions(leaf)%column
 case(9);bad%expressions(root)%kind=ex_variable
 case(10);bad%expressions(root)%third=leaf
 case(11);bad%expressions(root)%rank=1
 case(12);bad%expressions(root)%real_kind=8
 case(13);bad%expressions(root)%character_len=8
 case(14);bad%expressions(root)%parenthesized=.true.
 case(15);bad%expressions(root)%stride=leaf
 case(16);bad%expressions(root)%left2=leaf
 case(17);bad%expressions(root)%scope=1
 case(18);bad%code(pc)%b=leaf
 case(19);bad%code(pc)%items(1)=bad%code(pc2)%items(1)
 case(20);bad%code(pc)%a=bad%code(pc)%items(1)
 case(21);bad%code(pc)%op=op_read_external
 case(22);bad%expressions(idx)%op='-'
 case(23);bad%expressions(root)%value%i=1
 case(24);bad%expressions(root)%triplet(2)=.true.
 end select
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call check(d%code/=0,'forged source/schema rejected')
 enddo
 call parse_subset('program p'//nl//'character(4)::t'//nl//'integer::n,s'//nl// &
 't=" 7  "'//nl//'read(unit=t(:),fmt=*,iostat=s)n'//nl// &
 'if(s/=0.or.n/=7)error stop 1'//nl//'end program',p,d)
 call check(d%code==0,'omitted bounds parse')
 call verify_frontend('program p'//nl//'character(4)::t'//nl//'integer::n,s'//nl// &
 't=" 7  "'//nl//'read(unit=t(:),fmt=*,iostat=s)n'//nl// &
 'if(s/=0.or.n/=7)error stop 1'//nl//'end program',p,d)
 call check(d%code==0,'omitted bounds bind')
 call execute_program(p,d);call check(d%code==0,'omitted bounds execution')
 d=diagnostic_t();call verify_frontend(source,good,d);call check(d%code==0,'healthy binding retry')
 call execute_program(good,d);call check(d%code==0,'healthy execution retry')
 print *,'PASS: internal substring READ frontend checks:',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED ',checks,' mutation',k,' ',label
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
