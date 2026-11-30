! SPDX-License-Identifier: MIT
program test_open_newunit_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,input_resource_t,initialize_io_registry
 implicit none
 character(*),parameter::nl=new_line('a'),source='program p'//nl// &
 'integer::u,v,s,x'//nl//'character(8)::name'//nl//'name="input"'//nl// &
 'open(newunit=u,action="read",iostat=s,file=trim(name))'//nl// &
 'if(s/=0.or.u>=-1)error stop 1'//nl//'read(u,*)x'//nl//'if(x/=11)error stop 2'//nl// &
 'open(newunit=v,file="second",action="read")'//nl//'if(v==u)error stop 3'//nl// &
 'close(u)'//nl//'close(v)'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 type(io_registry_t)::registry
 type(input_resource_t)::inputs(2)
 integer::checks=0,j,k,pc,pc2,root,root2
 character(:),allocatable::pointer_source
 inputs(1)%name='input';inputs(1)%data='11'//nl
 inputs(2)%name='second';inputs(2)%data='22'//nl
 call parse_subset(source,p,d);call check(d%code==0,'parse')
 call verify_frontend(source,p,d);call check(d%code==0,'bind')
 call initialize_io_registry(registry,d,resources=inputs)
 call execute_program(p,d,io_registry=registry);call check(d%code==0,'distinct negative virtual handles')
 pc=0;pc2=0
 do j=1,p%nc
 if(p%code(j)%op/=op_open_read)cycle
 if(pc==0)then
 pc=j
 else
 pc2=j
 endif
 enddo
 call check(min(pc,pc2)>0,'distinct NEWUNIT occurrences')
 root=p%code(pc)%a;root2=p%code(pc2)%a
 do k=1,20
 bad=p
 select case(k)
 case(1);bad%code(pc)%a=root2
 case(2);bad%code(pc)%a=bad%code(pc)%c
 case(3);bad%code(pc)%c=root
 case(4);bad%expressions(root)%column=1
 case(5);bad%expressions(root)%line=bad%expressions(root2)%line
 case(6);bad%expressions(root)%rank=1
 case(7);bad%expressions(root)%typ=ty_real
 case(8);bad%expressions(root)%parenthesized=.true.
 case(9);bad%code(pc)%a=bad%code(pc)%b
 case(10);bad%code(pc)%b=root
 case(11);bad%code(pc)%scope=1
 case(12);bad%expressions(root)%scope=1
 case(13);bad%expressions(root)%value%i=1
 case(14);bad%code(pc)%format='(a)'
 case(15);bad%code(pc)%symbol=bad%expressions(root)%symbol
 case(16);bad%code(pc)%items(1)=root
 case(17);bad%code(pc)%err_expr=root
 case(18);bad%code(pc)%statement_label=10
 case(19);bad%code(pc)%d=0
 case(20);bad%code(pc)%d=2
 end select
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call check(d%code/=0,'forged metadata/source rejected')
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'healthy binding retry')
 call initialize_io_registry(registry,d,resources=inputs)
 call execute_program(p,d,io_registry=registry);call check(d%code==0,'healthy execution retry')
 call parse_subset('program p'//nl//'integer::u'//nl//'u=20'//nl// &
 'open(unit=u,file="input",action="read")'//nl//'end program',bad,d)
 call check(d%code==0,'ordinary UNIT parse')
 do j=1,bad%nc
 if(bad%code(j)%op==op_open_read)pc=j
 enddo
 bad%code(pc)%d=1
 call check(valid_registry_inquire(bad,bad%code(pc)),'forged NEWUNIT structurally valid')
 d=diagnostic_t();call verify_frontend('program p'//nl//'integer::u'//nl//'u=20'//nl// &
 'open(unit=u,file="input",action="read")'//nl//'end program',bad,d)
 call check(d%code/=0,'ordinary UNIT source cannot become NEWUNIT')
 pointer_source='module m'//nl//'contains'//nl//'subroutine f(p)'//nl// &
 'integer,pointer,intent(in)::p(:)'//nl//'logical::linked'//nl//'integer::u'//nl// &
 'linked=associated(p)'//nl//'open(newunit=u,file="input",action="read")'//nl// &
 'close(u)'//nl//'end subroutine'//nl//'end module'//nl//'program main'//nl//'integer::x'//nl//'x=1'//nl//'end program'
 call parse_subset(pointer_source,bad,d);call check(d%code==0,'pointer inquiry source parse')
 call check(bad%expressions(1)%kind==ex_variable,'expression one is variable')
 call check(bad%symbols(bad%expressions(1)%symbol)%is_pointer,'expression one is pointer inquiry operand')
 call verify_frontend(pointer_source,bad,d);call check(d%code==0,'NEWUNIT mode not scanned as pointer root')
 print *,'PASS: OPEN NEWUNIT frontend checks:',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED ',checks,' mutation',k,' ',label,' line ',d%line,' column ',d%column
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
