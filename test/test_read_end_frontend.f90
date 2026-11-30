! SPDX-License-Identifier: MIT
program test_read_end_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,input_resource_t,initialize_io_registry
 implicit none
 character(*),parameter::nl=new_line('a'),source='program p'//nl//'integer::n'//nl// &
 'n=count_records()'//nl//'if(n/=2)error stop 1'//nl//'contains'//nl// &
 'integer function count_records()result(n)'//nl//'integer::u,s'//nl// &
 'open(newunit=u,file="input",action="read")'//nl//'n=0'//nl//'do'//nl// &
 'read(unit=u,fmt=*,end=00123,iostat=s)'//nl//'n=n+1'//nl//'end do'//nl// &
 '00123 continue'//nl//'close(u)'//nl//'end function'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 type(io_registry_t)::registry
 type(input_resource_t)::inputs(1)
 integer::checks=0,j,k,pc,target,root
 inputs(1)%name='input';inputs(1)%data='one'//nl//'two'//nl
 call parse_subset(source,p,d);call check(d%code==0,'parse')
 call verify_frontend(source,p,d);call check(d%code==0,'bind')
 call initialize_io_registry(registry,d,resources=inputs)
 call execute_program(p,d,io_registry=registry);call check(d%code==0,'EOF exits bare loop at labeled CONTINUE')
 pc=0
 do j=1,p%nc
 if(p%code(j)%op==op_read_external)pc=j
 enddo
 call check(pc>0,'READ located');root=p%code(pc)%end_expr;target=p%code(pc)%end_target
 call check(root>0.and.target>pc,'distinct END metadata')
 do k=1,21
 bad=p
 select case(k)
 case(1);bad%code(pc)%end_expr=0
 case(2);bad%code(pc)%end_target=0
 case(3);bad%code(pc)%end_target=pc
 case(4);bad%code(pc)%end_target=target+1
 case(5);bad%expressions(root)%value%i=124
 case(6);bad%expressions(root)%column=bad%expressions(bad%code(pc)%a)%column
 case(7);bad%expressions(root)%line=bad%code(target)%line
 case(8);bad%code(target)%statement_label=124
 case(9);bad%code(target)%statement_label=0
 case(10);bad%code(pc)%err_expr=root
 case(11);bad%code(pc)%end_expr=bad%code(pc)%b
 case(12);bad%code(pc)%end_target=bad%nc+1
 case(13);bad%code(target)%scope=0
 case(14);bad%code(target)%op=op_return
 case(15);bad%code(target)%column=1
 case(16);bad%code(pc)%end_expr=-1
 case(17);bad%code(pc)%b=root
 case(18);bad%expressions(root)%parenthesized=.true.
 case(19);bad%expressions(root)%real_kind=8
 case(20);bad%code(target)%end_expr=root
 case(21);bad%code(pc)%statement_label=123
 end select
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call check(d%code/=0,'forged END/label source or schema rejected')
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'healthy bind retry')
 call initialize_io_registry(registry,d,resources=inputs)
 call execute_program(p,d,io_registry=registry);call check(d%code==0,'healthy execution retry')
 print *,'PASS: READ END frontend checks:',checks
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
