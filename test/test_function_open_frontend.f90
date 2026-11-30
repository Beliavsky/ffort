! SPDX-License-Identifier: MIT
program test_function_open_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,input_resource_t,initialize_io_registry
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::u,x,v'//nl//'logical::opened'//nl// &
 'u=20'//nl//'x=indirect(u)'//nl//'if(x/=0)error stop 1'//nl// &
 'inquire(unit=u,opened=opened)'//nl//'if(.not.opened)error stop 2'//nl// &
 'read(u,*)v'//nl//'if(v/=11)error stop 3'//nl//'close(u)'//nl// &
 'x=finish(u)'//nl//'if(x/=0)error stop 4'//nl//'close(u)'//nl//'contains'//nl// &
 'function finish(u) result(r)'//nl//'integer,intent(in)::u'//nl//'integer::r,other'//nl// &
 'open(unit=u,file="input",action="read",status="old",iostat=r)'//nl//'end function'//nl// &
 'function writer(u) result(r)'//nl//'integer,intent(in)::u'//nl//'integer::r,other'//nl// &
 'open(unit=u,file="output",action="write",status="replace",iostat=r)'//nl//'end function'//nl// &
 'function indirect(u) result(r)'//nl//'integer,intent(in)::u'//nl//'integer::r'//nl// &
 'r=finish(u)'//nl//'end function'//nl//'end program'
 type(program_t)::p,bad
 character(:),allocatable::optional_source,unknown_source
 type(diagnostic_t)::d
 type(io_registry_t)::registry
 type(input_resource_t)::inputs(1)
 integer::checks=0,k,j,pc,owner,root,alt,form,saved_status
 inputs(1)%name='input';inputs(1)%data='11'//nl
 call parse_subset(source,p,d);call expect(d%code==0,'parse')
 call verify_frontend(source,p,d);call expect(d%code==0,'bind')
 call initialize_io_registry(registry,d,resources=inputs)
 call execute_program(p,d,io_registry=registry);call expect(d%code==0,'OPEN function connects explicit virtual input')
 do form=1,2
 owner=0;alt=0;pc=0
 do j=1,p%np
 if(form==1.and.p%procedures(j)%name=='finish')owner=j
 if(form==2.and.p%procedures(j)%name=='writer')owner=j
 enddo
 do j=1,p%ns
 if(p%symbols(j)%name=='other'.and.p%symbols(j)%scope==owner)alt=j
 enddo
 do j=1,p%nc
 if((p%code(j)%op==op_open_read.or.p%code(j)%op==op_open_write).and.p%code(j)%scope==owner)pc=j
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
 call expect(d%code/=0,'OPEN source/schema mutation rejected')
 enddo
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call expect(d%code==0,'healthy binding retry')
 call initialize_io_registry(registry,d,resources=inputs)
 call execute_program(p,d,io_registry=registry);call expect(d%code==0,'healthy fresh registry retry')
 ! Explicit status omission uses a zero root, not a fabricated default literal.
 optional_source='program p'//nl//'contains'//nl//'integer function f(u) result(r)'//nl// &
 'integer,intent(in)::u'//nl//'open(u,file="input",action="read",iostat=r)'//nl// &
 'end function'//nl//'end program'
 call parse_subset(optional_source,p,d);call expect(d%code==0,'omitted STATUS parses')
 call verify_frontend(optional_source,p,d);call expect(d%code==0,'omitted STATUS binds')
 pc=0
 do j=1,p%nc
 if(p%code(j)%op==op_open_read)pc=j
 enddo
 call expect(pc>0,'read OPEN retained for omission')
 call expect(p%code(pc)%items(2)==0,'omission is zero STATUS root')
 bad=p;bad%ne=bad%ne+1
 bad%expressions(bad%ne)=bad%expressions(bad%code(pc)%items(1))
 bad%expressions(bad%ne)%value%s='unknown';bad%expressions(bad%ne)%character_len=7
 bad%code(pc)%items(2)=bad%ne
 call expect(valid_registry_inquire(bad,bad%code(pc)),'fabricated valid STATUS is structurally admitted')
 call verify_frontend(optional_source,bad,d);call expect(d%code/=0,'forged absent STATUS root rejects')
 bad=p;bad%code(pc)%items(1)=0
 call verify_frontend(optional_source,bad,d);call expect(d%code/=0,'zero ACTION still rejects')
 bad=p;bad%code(pc)%items=[bad%code(pc)%items,0]
 call verify_frontend(optional_source,bad,d);call expect(d%code/=0,'extra zero POSITION slot rejects')
 unknown_source='program p'//nl//'contains'//nl//'integer function f(u) result(r)'//nl// &
 'integer,intent(in)::u'//nl//'character(*),parameter::status_name="unknown"'//nl// &
 'open(u,file="input",action="read",status=status_name,iostat=r)'//nl// &
 'end function'//nl//'end program'
 call parse_subset(unknown_source,p,d);call expect(d%code==0,'UNKNOWN parameter parses')
 call verify_frontend(unknown_source,p,d);call expect(d%code==0,'UNKNOWN parameter source binds')
 pc=0
 do j=1,p%nc
 if(p%code(j)%op==op_open_read)pc=j
 enddo
 call expect(pc>0,'UNKNOWN remains read OPEN')
 saved_status=p%code(pc)%items(2)
 bad=p;bad%code(pc)%items(2)=0
 call expect(valid_registry_inquire(bad,bad%code(pc)),'omission structurally admitted')
 call verify_frontend(unknown_source,bad,d);call expect(d%code/=0,'present STATUS cannot disappear from source')
 bad=p;bad%expressions(saved_status)%column=bad%expressions(bad%code(pc)%items(1))%column
 call verify_frontend(unknown_source,bad,d);call expect(d%code/=0,'UNKNOWN parameter occurrence binds independently')
 d=diagnostic_t();call verify_frontend(unknown_source,p,d);call expect(d%code==0,'UNKNOWN healthy binding retry')
 print *,'PASS: function OPEN frontend checks:',checks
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
