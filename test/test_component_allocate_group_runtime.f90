! SPDX-License-Identifier: MIT
program test_component_allocate_group_runtime
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::src,decl,body,objects
 character(20)::num,owner
 type(program_t)::p,q
 type(diagnostic_t)::d
 integer::checks=0,j,k,n,pc
 decl='real(8),allocatable::r(:,:)'//nl//'integer,allocatable::i(:)'//nl// &
 'logical,allocatable::l(:)'//nl//'character(3),allocatable::c(:)'//nl
 call run(decl,'allocate(a%r(-1:1,0:1),a%i(2),b%l(3),b%c(0))'//nl// &
 'a%r=2.0_8;a%i=4;b%l=.true.'//nl// &
 'if(size(a%r)/=6.or.any(lbound(a%r)/=[-1,0]))error stop 1'//nl// &
 'if(any(a%i/=4).or..not.all(b%l).or.size(b%c)/=0)error stop 2',.true.)
 call run(decl,'allocate(a%i(1),b%i(1))'//nl//'a%i=3;b%i=7'//nl// &
 'if(a%i(1)/=3.or.b%i(1)/=7)error stop 1',.true.)
 call run(decl,'allocate(a%i(4000),a%r(100,100))',.false.)
 call run(decl,'allocate(a%i(1))'//nl//'allocate(b%i(2),a%i(3))',.false.)
 call run('character(:),allocatable::x(:),y(:)'//nl, &
 'allocate(character(5)::a%x(2),a%y(0),b%x(-2:0))'//nl// &
 'a%x="abcdef";b%x="q"'//nl// &
 'if(len(a%y)/=5.or.a%x(1)/="abcde".or.b%x(-2)/="q    ")error stop 1',.true.)
 call run('character(:),allocatable::x(:),y(:)'//nl, &
 'allocate(character(0)::a%x(2),a%y(1))'//nl// &
 'if(a%x(1)/="".or.a%y(1)/="")error stop 1',.true.)
 decl=''
 do j=1,16
  write(num,'(i0)')j
  decl=decl//'integer,allocatable::x'//trim(num)//'(:)'//nl
 enddo
 do n=16,64,48
  objects='';body=''
  do j=1,n
   write(num,'(i0)')mod(j-1,16)+1
   owner=achar(iachar('a')+(j-1)/16)
   if(j>1)objects=objects//', &'//nl//'& '
   objects=objects//trim(owner)//'%x'//trim(num)//'(1)'
   ! Sampling each owner's endpoints avoids spending the conservative
   ! record-copy reservation on 64 redundant inquiry expression trees.
   if(mod(j-1,16)==0.or.mod(j,16)==0) &
    body=body//'if(size('//trim(owner)//'%x'//trim(num)//')/=1)error stop 1'//nl
  enddo
  call run(decl,'allocate('//objects//')'//nl//body,.true.)
 enddo
 ! Canonical two-object fixture for independent malformed metadata checks.
 call parse('integer,allocatable::x(:),y(:)'//nl,'allocate(a%x(1),a%y(2))')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_allocate.and.p%code(j)%d==1)pc=j
 enddo
 call require(pc>0,'group opcode')
 do k=1,8
  q=p
  select case(k)
  case(1);q%code(pc+1)%component=q%code(pc)%component
  case(2);q%code(pc+1)%symbol=q%ns+1
  case(3);q%code(pc+1)%d=1
  case(4);q%code(pc+1)%target=0
  case(5);q%code(pc+1)%op=op_deallocate
  case(6);q%code(pc+1)%b=q%ne+1
  case(7);q%code(pc+1)%items(2)=q%ne+1
  case(8);q%code(pc+1)%component=0
  end select
  call require(.not.valid_component_allocation_group(q,pc),'forged group gate')
  call execute_program(q,d)
  call require(d%code/=0,'forged group runtime')
 enddo
 print '(a,i0)','Component ALLOCATE group checks passed: ',checks
contains
 subroutine parse(fields,code)
  character(*),intent(in)::fields,code
  src='module m'//nl//'type::box'//nl//fields//'end type'//nl//'end module'//nl// &
  'program p'//nl//'use m'//nl//'type(box)::a,b,c,d'//nl//code//nl//'end program'
  call parse_subset(src,p,d)
  call require(d%code==0,'parse group fixture')
 end subroutine
 subroutine run(fields,code,good)
  character(*),intent(in)::fields,code
  logical,intent(in)::good
  call parse(fields,code)
  call execute_program(p,d)
  call require((d%code==0).eqv.good,'group runtime result')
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
