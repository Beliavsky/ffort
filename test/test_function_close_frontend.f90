! SPDX-License-Identifier: MIT
program test_function_close_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,input_resource_t,initialize_io_registry
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::u,x,a(3)'//nl//'logical::opened'//nl// &
 'u=20'//nl//'open(u,file="input",action="read",status="old")'//nl// &
 'x=indirect(u)'//nl//'if(x/=0)error stop 1'//nl//'inquire(unit=u,opened=opened)'//nl// &
 'if(opened)error stop 2'//nl//'open(u,file="input",action="read",status="old")'//nl// &
 'a=finish(u)'//nl//'if(any(a/=0))error stop 3'//nl//'inquire(unit=u,opened=opened)'//nl// &
 'if(opened)error stop 4'//nl//'contains'//nl// &
 'function finish(u) result(r)'//nl//'integer,intent(in)::u'//nl//'integer::r,other'//nl// &
 'close(unit=u,status="keep",iostat=r)'//nl//'end function'//nl// &
 'function indirect(u) result(r)'//nl//'integer,intent(in)::u'//nl//'integer::r'//nl// &
 'r=finish(u)'//nl//'end function'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 type(io_registry_t)::registry
 type(input_resource_t)::inputs(1)
 integer::checks=0,k,j,pc,owner,root,alt
 inputs(1)%name='input';inputs(1)%data='11'//nl
 call parse_subset(source,p,d);call expect(d%code==0,'parse')
 call verify_frontend(source,p,d);call expect(d%code==0,'bind')
 call initialize_io_registry(registry,d,resources=inputs)
 call execute_program(p,d,io_registry=registry);call expect(d%code==0,'close function disconnects preopened virtual resource')
 owner=0;alt=0;pc=0
 do j=1,p%np
 if(p%procedures(j)%name=='finish')owner=j
 enddo
 do j=1,p%ns
 if(p%symbols(j)%name=='other'.and.p%symbols(j)%scope==owner)alt=j
 enddo
 do j=1,p%nc
 if(p%code(j)%op==op_close_keep.and.p%code(j)%scope==owner)pc=j
 enddo
 call expect(pc>0.and.owner>0.and.alt>0,'located')
 root=p%code(pc)%c
 do k=1,16
 bad=p
 select case(k)
 case(1);bad%expressions(root)%symbol=alt
 case(2);bad%code(pc)%scope=0
 case(3);bad%procedures(owner)%is_pure=.true.
 case(4);bad%procedures(owner)%is_simple=.true.
 case(5);bad%procedures(owner)%is_elemental=.true.
 case(6);bad%code(pc)%a=root
 case(7);bad%code(pc)%c=bad%code(pc)%a
 case(8);bad%expressions(root)%column=bad%expressions(p%code(pc)%a)%column
 case(9);bad%expressions(root)%rank=1
 case(10);bad%expressions(root)%typ=ty_real
 case(11);bad%code(pc)%format='(a)'
 case(12);bad%code(pc)%err_target=1
 case(13);bad%code(pc)%err_expr=bad%code(pc)%a
 case(14);bad%code(pc)%statement_label=10
 case(15);bad%code(pc)%items=[root,root,root]
 case(16);bad%expressions(bad%code(pc)%a)%column=bad%expressions(root)%column
 end select
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'CLOSE source/schema mutation rejected')
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call expect(d%code==0,'healthy binding retry')
 call initialize_io_registry(registry,d,resources=inputs)
 call execute_program(p,d,io_registry=registry);call expect(d%code==0,'healthy fresh registry retry')
 print *,'PASS: function CLOSE frontend checks:',checks
contains
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED ',checks,label,' mutation',k
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
