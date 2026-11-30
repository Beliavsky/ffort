! SPDX-License-Identifier: MIT
program test_component_read_runtime
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::src,body
 type(program_t)::p,q
 type(diagnostic_t)::d
 integer::checks=0,j,k,pc,root
 call run('allocate(a%r(-1:0,2:3))'//nl//'s="2.5"'//nl// &
 'read(s,*)a%r(-1,2)'//nl//'if(a%r(-1,2)/=2.5_8)error stop 1',.true.)
 call run('allocate(a%i(2))'//nl//'s="4,7"'//nl//'read(s,*)a%i(1),a%i(2)'//nl// &
 'if(any(a%i/=[4,7]))error stop 1',.true.)
 call run('allocate(a%l(2))'//nl//'s="T,.false."'//nl//'read(s,*)a%l(1),a%l(2)'//nl// &
 'if(.not.a%l(1).or.a%l(2))error stop 1',.true.)
 call run('allocate(character(3)::a%c(2))'//nl//'s="abcdef,q"'//nl// &
 'read(s,*)a%c(1),a%c(2)'//nl//'if(a%c(1)/="abc".or.a%c(2)/="q  ")error stop 1',.true.)
 call run('allocate(a%i(2))'//nl//'a%i=9'//nl//'s=",4"'//nl// &
 'read(s,*)a%i(1),a%i(2)'//nl//'if(any(a%i/=[9,4]))error stop 1',.true.)
 call run('allocate(a%i(2))'//nl//'a%i=9'//nl//'s="/"'//nl// &
 'read(s,*)a%i(1),a%i(2)'//nl//'if(any(a%i/=9))error stop 1',.true.)
 call run('allocate(a%i(2))'//nl//'a%i=9'//nl//'s="bad"'//nl// &
 'read(s,*,iostat=st)a%i(1)'//nl//'if(st==0.or.a%i(2)/=9)error stop 1',.true.)
 call run('allocate(a%i(2))'//nl//'a%i=9'//nl//'s="bad"'//nl// &
 'read(s,*,iostat=st)a%i(1)'//nl//'print *,a%i(1)',.false.)
 call run('allocate(a%i(2))'//nl//'s=",4"'//nl//'read(s,*)a%i(1),a%i(2)'//nl// &
 'print *,a%i(1)',.false.)
 call run('allocate(a%i(2))'//nl//'s="4"'//nl//'read(s,*)a%i(3)',.false.)
 call run('s="4"'//nl//'read(s,*)a%i(1)',.false.)
 call run('allocate(character(5)::tokens(2))'//nl//'tokens="3.25"'//nl// &
 'allocate(a%r(1,1))'//nl//'j=0'//nl//'read(tokens(j+1),*)a%r(1,1)'//nl// &
 'if(a%r(1,1)/=3.25_8)error stop 1',.true.)
 call run('allocate(character(0)::a%c(1))'//nl//'s=""'//nl// &
 'read(s,*,iostat=st)a%c(1)'//nl//'if(st>=0.or.a%c(1)/="")error stop 1',.true.)
 call parse('allocate(a%i(2))'//nl//'s="4"'//nl//'read(s,*)a%i(1)')
 pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_internal)pc=j
 enddo
 call require(pc>0,'READ opcode')
 root=p%code(pc)%items(1)
 do k=1,6
  q=p
  select case(k)
  case(1);q%expressions(root)%rank=1
  case(2);q%expressions(root)%symbol=1
  case(3);q%expressions(root)%left=q%ne+1
  case(4);q%expressions(root)%right=q%ne+1
  case(5);q%expressions(root)%third=q%ne+1
  case(6);q%expressions(root)%extent=1
  end select
  call execute_program(q,d)
  call require(d%code/=0,'forged component READ rejected')
 enddo
 print '(a,i0)','Component READ runtime checks passed: ',checks
contains
 subroutine parse(code)
  character(*),intent(in)::code
  src='module m'//nl//'type::box'//nl//'real(8),allocatable::r(:,:)'//nl// &
  'integer,allocatable::i(:)'//nl//'logical,allocatable::l(:)'//nl// &
  'character(:),allocatable::c(:)'//nl//'end type'//nl//'end module'//nl// &
  'program p'//nl//'use m'//nl//'type(box)::a'//nl//'character(30)::s'//nl// &
  'character(:),allocatable::tokens(:)'//nl//'integer::st,j'//nl//code//nl//'end program'
  call parse_subset(src,p,d)
  call require(d%code==0,'parse fixture')
 end subroutine
 subroutine run(code,good)
  character(*),intent(in)::code
  logical,intent(in)::good
  call parse(code);call execute_program(p,d)
  call require((d%code==0).eqv.good,'runtime result')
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
