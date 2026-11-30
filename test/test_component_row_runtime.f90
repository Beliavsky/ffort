! SPDX-License-Identifier: MIT
program test_component_row_runtime
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_runtime,only:execute_program,io_registry_t,output_resource_t,initialize_io_registry,get_output_resource
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::src,data
 type(program_t)::p,q
 type(diagnostic_t)::d
 type(io_registry_t)::registry
 type(output_resource_t)::outputs(1)
 logical::exists
 integer::checks=0,j,k,root
 call run('allocate(a%i(-1:0,2:4))'//nl//'a%i(-1,2)=1;a%i(-1,3)=2;a%i(-1,4)=3'//nl// &
 'write(u,"(3i2)")a%i(-1,:)',.true.,' 1 2 3'//nl)
 call run('allocate(a%i(2,2))'//nl//'a%i=7'//nl//'j=1'//nl// &
 'do j=1,2'//nl//'a%i(j,1)=j'//nl//'write(u,"(2i2)")a%i(j,:)'//nl//'end do', &
 .true.,' 1 7'//nl//' 2 7'//nl)
 call run('allocate(a%r(2,2))'//nl//'a%r=1.5_8'//nl// &
 'write(u,"(2f4.1)")a%r(2,:)',.true.,' 1.5 1.5'//nl)
 call run('allocate(a%l(2,2))'//nl//'a%l=.true.'//nl//'a%l(2,2)=.false.'//nl// &
 'write(u,"(2l2)")a%l(2,:)',.true.,' T F'//nl)
 call run('allocate(a%i(2,0))'//nl//'write(u,"(a)")"empty",a%i(1,:)',.true.,'empty'//nl)
 call run('allocate(a%i(2,2))'//nl//'a%i(1,1)=1'//nl// &
 'write(u,"(2i2)")a%i(1,:)',.false.)
 call run('allocate(a%i(2,0))'//nl//'write(u,"(i2)")a%i(3,:)',.false.)
 call run('write(u,"(i2)")a%i(1,:)',.false.)
 call run('allocate(a%i(2,2))'//nl//'a%i=5'//nl//'j=1'//nl// &
 'write(u,"(a,2i2)")trim("label "),a%i(j+1,:)',.true.,'label 5 5'//nl)
 call parse('allocate(a%i(2,2))'//nl//'a%i=1'//nl//'write(u,"(2i2)")a%i(1,:)')
 root=0
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_component_row)root=j
 enddo
 call require(root>0,'row opcode')
 do k=1,8
  q=p
  select case(k)
  case(1);q%expressions(root)%rank=2
  case(2);q%expressions(root)%extent=2
  case(3);q%expressions(root)%left=q%ne+1
  case(4);q%expressions(root)%right=q%ne+1
  case(5);q%expressions(root)%symbol=1
  case(6);q%expressions(root)%third=1
  case(7);q%expressions(root)%dims(1)=2
  case(8);q%expressions(root)%real_kind=2
  end select
  call require(.not.valid_component_row_uses(q),'forged row use gate')
  call reset();call execute_program(q,d,io_registry=registry)
  call require(d%code/=0,'forged row runtime')
 enddo
 print '(a,i0)','Component row runtime checks passed: ',checks
contains
 subroutine parse(code)
  character(*),intent(in)::code
  src='module m'//nl//'type::box'//nl//'integer,allocatable::i(:,:)'//nl// &
  'real(8),allocatable::r(:,:)'//nl//'logical,allocatable::l(:,:)'//nl// &
  'end type'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
  'type(box)::a'//nl//'integer::u,j'//nl//'open(newunit=u,file="sink",status="replace")'//nl// &
  code//nl//'close(u)'//nl//'end program'
  call parse_subset(src,p,d);call require(d%code==0,'parse fixture')
 end subroutine
 subroutine reset()
  outputs(1)=output_resource_t(name='sink');d=diagnostic_t()
  call initialize_io_registry(registry,d,outputs=outputs)
  if(d%code/=0)error stop 'registry'
 end subroutine
 subroutine run(code,good,expected)
  character(*),intent(in)::code
  logical,intent(in)::good
  character(*),intent(in),optional::expected
  call parse(code);call reset();call execute_program(p,d,io_registry=registry)
  call require((d%code==0).eqv.good,'runtime result')
  if(.not.good)then
   d=diagnostic_t()
   call get_output_resource(registry,'sink',data,exists,d)
   call require(d%code==0.and.exists.and.len(data)==0,'failed row emits no output')
  endif
  if(present(expected))then
   call get_output_resource(registry,'sink',data,exists,d)
   call require(d%code==0.and.exists,'virtual output exists')
   if(data/=expected)print *,'actual=[',data,'] expected=[',expected,']'
   call require(data==expected,'column-major selected output')
  endif
 end subroutine
 subroutine require(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  if(.not.ok)then
   print *,label
   if(allocated(d%message))print *,d%message
   error stop 1
  endif
  checks=checks+1
 end subroutine
end program
