! SPDX-License-Identifier: MIT
program test_function_resource_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program,io_registry_t,output_resource_t,initialize_io_registry,get_output_resource
 implicit none
 character(*),parameter::nl=new_line('a'),source='program p'//nl// &
 'integer::u,r'//nl//'u=20'//nl//'open(u,file="out",action="write",status="replace")'//nl// &
 'r=wrapper(u)'//nl//'if(r/=20)error stop 1'//nl//'close(u)'//nl//'contains'//nl// &
 'function wrapper(u)result(r)'//nl//'integer,intent(in)::u'//nl//'integer::r'//nl// &
 'r=worker(u)'//nl//'end function'//nl// &
 'function worker(u)result(r)'//nl//'integer,intent(in)::u'//nl//'integer::r,s,other'//nl// &
 'logical::opened'//nl//'inquire(file="out",number=r)'//nl// &
 'inquire(unit=u,opened=opened,iostat=s)'//nl//'if(.not.opened.or.s/=0)error stop 2'//nl// &
 'write(u,"(i0)",iostat=s)7'//nl//'if(s/=0)error stop 3'//nl// &
 'write(u,*)8'//nl//'end function'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 type(io_registry_t)::registry
 type(output_resource_t)::outputs(1)
 character(:),allocatable::data,ordinary_source
 logical::exists
 integer::checks=0,j,k,wrapper,worker,qfile,qopened,wplain,wformatted
 outputs(1)%name='out'
 call parse_subset(source,p,d);call check(d%code==0,'parse ordinary resource chain')
 call verify_frontend(source,p,d);call check(d%code==0,'bind resource operations')
 call initialize_io_registry(registry,d,outputs=outputs)
 call execute_program(p,d,io_registry=registry);call check(d%code==0,'execute explicit virtual resources')
 call get_output_resource(registry,'out',data,exists,d)
 call check(d%code==0.and.exists.and.data=='7'//nl//' 8'//nl,'ordered output bytes')
 wrapper=0;worker=0;qfile=0;qopened=0;wplain=0;wformatted=0
 do j=1,p%np
  if(p%procedures(j)%name=='wrapper')wrapper=j
  if(p%procedures(j)%name=='worker')worker=j
 enddo
 do j=1,p%nc
  select case(p%code(j)%op)
  case(op_inquire_file);qfile=j
  case(op_inquire_opened);qopened=j
  case(op_print);if(p%code(j)%a>0)wplain=j
  case(op_write_external);wformatted=j
  end select
 enddo
 call check(min(wrapper,worker,qfile,qopened,wplain,wformatted)>0,'located exact operation classes')
 do k=1,18
  bad=p
  select case(k)
  case(1);bad%procedures(wrapper)%is_pure=.true.
  case(2);bad%procedures(wrapper)%is_simple=.true.
  case(3);bad%procedures(wrapper)%is_elemental=.true.
  case(4);bad%procedures(worker)%is_elemental=.true.
  case(5);bad%code(qfile)%a=bad%code(qopened)%a
  case(6);bad%code(qopened)%a=bad%code(qfile)%a
  case(7);bad%code(qfile)%b=bad%code(qopened)%b
  case(8);bad%code(qopened)%b=bad%code(qfile)%b
  case(9);bad%code(wplain)%a=0
  case(10);bad%code(wformatted)%a=0
  case(11);bad%code(qfile)%scope=wrapper
  case(12);bad%code(qopened)%scope=wrapper
  case(13);bad%code(wplain)%scope=wrapper
  case(14);bad%code(wformatted)%scope=wrapper
  case(15);bad%code(qfile)%d=1
  case(16);bad%code(wformatted)%format='(a)'
  case(17);bad%code(wplain)%symbol=0
  case(18);bad%code(qopened)%c=bad%code(qopened)%a
  end select
  d=diagnostic_t();call verify_frontend(source,bad,d)
  call check(d%code/=0,'source role or ancestry mutation rejected')
 enddo
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'healthy retry')
 j=index(source,'function wrapper')
 ordinary_source=source(:j-1)//'impure elemental '//source(j:)
 call parse_subset(ordinary_source,bad,d);call check(d%code/=0,'explicit IMPURE ELEMENTAL to ordinary bridge rejects')
 j=index(source,'function worker')
 ordinary_source=source(:j-1)//'impure elemental '//source(j:)
 call parse_subset(ordinary_source,bad,d);call check(d%code/=0,'ordinary to explicit IMPURE ELEMENTAL bridge rejects')
 j=index(source,'function wrapper')
 ordinary_source=source(:j-1)//'pure '//source(j:)
 call parse_subset(ordinary_source,bad,d);call check(d%code/=0,'PURE source ancestor rejects')
 print *,'PASS: function resource frontend checks:',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'check',checks,'mutation',k,trim(label)
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
