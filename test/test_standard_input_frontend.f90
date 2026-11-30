! SPDX-License-Identifier: MIT
program test_standard_input_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 implicit none
 character(*),parameter::nl=new_line('a'),source='program p'//nl// &
 'character(8)::text,other'//nl//'integer::u,s'//nl//'u=20'//nl// &
 'read(*,"(a) ",iostat=s)text'//nl//'read(u,"(A)",iostat=s)other'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::checks=0,j,k,pc,pc2,item,item2
 call parse_subset(source,p,d);call check(d%code==0,'parse')
 call verify_frontend(source,p,d);call check(d%code==0,'bind')
 pc=0;pc2=0
 do j=1,p%nc
 if(p%code(j)%op/=op_read_external)cycle
 if(p%code(j)%a==0)then
 pc=j
 else
 pc2=j
 endif
 enddo
 call check(min(pc,pc2)>0,'distinct standard and resource read')
 item=p%code(pc)%items(1);item2=p%code(pc2)%items(1)
 do k=1,18
 bad=p
 select case(k)
 case(1);bad%code(pc)%a=bad%code(pc2)%a
 case(2);bad%code(pc2)%a=0
 case(3);bad%code(pc)%items(1)=item2
 case(4);bad%expressions(item)%column=1
 case(5);bad%expressions(item)%line=bad%expressions(item2)%line
 case(6);bad%code(pc)%b=bad%code(pc2)%a
 case(7);bad%code(pc)%b=0
 case(8);bad%code(pc)%items=[item,item2]
 case(9);deallocate(bad%code(pc)%format)
 case(10);bad%code(pc)%format='(I3)'
 case(11);bad%code(pc)%format_expr=item2
 case(12);bad%code(pc)%op=op_read_internal
 case(13);bad%expressions(item)%parenthesized=.true.
 case(14);bad%expressions(item)%typ=ty_integer
 case(15);bad%code(pc)%symbol=bad%expressions(item)%symbol
 case(16);bad%code(pc)%err_expr=item
 case(17);bad%code(pc)%statement_label=10
 case(18);bad%code(pc)%a=-1
 end select
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call check(d%code/=0,'forged source/schema rejected')
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'healthy retry')
 print *,'PASS: standard-input frontend checks:',checks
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
