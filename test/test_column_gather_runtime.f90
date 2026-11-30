! SPDX-License-Identifier: MIT
program test_column_gather_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source,kinddecl
 type(program_t)::p,q
 type(diagnostic_t)::d
 integer::checks=0,i,j,k,g,child
 do k=1,4
  select case(k)
  case(1);kinddecl='integer'
  case(2);kinddecl='integer(kind=8)'
  case(3);kinddecl='real'
  case(4);kinddecl='real(kind=8)'
  end select
  source='program p'//nl//kinddecl//'::a(-1:1,4:5),b(3,3)'//nl//'integer::c(3)'//nl// &
   'a=reshape([1,2,3,4,5,6],[3,2])'//nl//'c=[5,4,5]'//nl//'b=a(:,c)'//nl// &
   'if(any(b/=reshape([4,5,6,1,2,3,4,5,6],[3,3])))error stop 1'//nl//'end program'
  call compile(source);call execute_program(p,d);call check(d%code==0,'column order, duplicates, bounds and numeric kind')
 enddo
 g=0
 do i=1,p%ne
  if(p%expressions(i)%kind==ex_gather_rows)g=i
 enddo
 call check(g>0,'column gather exists');child=p%expressions(g)%left2
 do j=1,35
  q=p
  associate(e=>q%expressions(g))
  select case(j)
  case(1);e%symbol=0
  case(2);e%rank=1
  case(3);e%extent=0
  case(4);e%dims=[3_int64,3_int64,1_int64]
  case(5);e%typ=ty_logical
  case(6);e%real_kind=16
  case(7);e%left=child
  case(8);e%left2=0
  case(9);e%right=1
  case(10);e%stride=1
  case(11);e%right2=1
  case(12);e%stride2=1
  case(13);e%left3=1
  case(14);e%right3=1
  case(15);e%stride3=1
  case(16);e%third=1
  case(17);e%triplet(1)=.false.
  case(18);e%triplet(2)=.true.
  case(19);e%args=[integer::]
  case(20);e%op='forged'
  case(21);e%left2=p%ne+1
  case(22);e%left2=g
  case(23);q%expressions(child)%typ=ty_real
  case(24);q%expressions(child)%rank=2
  case(25);q%expressions(child)%real_kind=16
  case(26);e%character_len=3
  case(27);e%intrinsic_mask=1
  case(28);e%length_expr=1
  case(29);e%constructor_kind_expr=1
  case(30);e%constructor_owner=1
  case(31);e%value%i=1
  case(32);e%value%s='forged'
  case(33);q%expressions(child)%scope=1
  case(34);q%expressions(child)%lexical_block=1
  case(35);e%triplet(3)=.true.
  end select
  end associate
  d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'runtime malformed column descriptor/selector')
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'frontend malformed column descriptor/selector')
 enddo
 ! Source positions of selector operators and calls come from trusted AST tokens.
 do k=1,3
  select case(k)
  case(1);kinddecl='-v'
  case(2);kinddecl='v+4'
  case(3);kinddecl='pack(-v,v<0)'
  end select
  source='program p'//nl//'integer::a(2,3),b(2,2),v(2)'//nl// &
   'a=1'//nl//'v=[-3,-1]'//nl//'b=a(:,'//kinddecl//')'//nl//'end program'
  call compile(source);call execute_program(p,d);call check(d%code==0,'selector operator/call positive')
  do i=1,p%ne
   if(p%expressions(i)%kind==ex_gather_rows)g=i
  enddo
  child=p%expressions(g)%left2
  q=p;q%expressions(child)%column=999
  d=diagnostic_t();call verify_frontend(source,q,d)
  call check(d%code/=0,'selector operator/call source occurrence mutation')
 enddo
 ! Empty result through PACK, including zero selected columns.
 call compile('program p'//nl//'integer::a(2,3),v(3)'//nl//'a=1'//nl//'v=[1,2,3]'//nl// &
  'if(size(a(:,pack(v,v<0)))/=0)error stop 1'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'PACK empty column vector')
 ! Every vector entry remains checked when the first extent is empty.
 call compile('program p'//nl//'integer::a(0,2),b(0,1),v(1)'//nl//'v=[3]'//nl// &
  'b=a(:,v)'//nl//'end program')
 call execute_program(p,d);call check(d%code/=0,'empty other axis does not hide out of bounds column')
 call compile('program p'//nl//'integer::a(2,2),b(2,1),v(1)'//nl//'a=1'//nl//'v=[0]'//nl// &
  'b=a(:,v)'//nl//'end program')
 call execute_program(p,d);call check(d%code/=0,'lower out of bounds column')
 ! Gather is frozen before INTENT(OUT) deallocates the aliased source.
 call compile('program p'//nl//'integer,allocatable::a(:,:)'//nl//'integer::v(3)'//nl// &
  'allocate(a(2,3))'//nl//'a=reshape([1,2,3,4,5,6],[2,3])'//nl//'v=[3,1,3]'//nl// &
  'call replace((a(:,pack(v,v>0))),a)'//nl// &
  'if(any(a/=reshape([5,6,1,2,5,6],[2,3])))error stop 1'//nl// &
  'contains'//nl//'subroutine replace(x,y)'//nl//'integer,intent(in)::x(:,:)'//nl// &
  'integer,allocatable,intent(out)::y(:,:)'//nl//'allocate(y(size(x,1),size(x,2)))'//nl// &
  'y=x'//nl//'end subroutine'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'aliased parenthesized PACK gather snapshot')
 d=diagnostic_t();call execute_program(p,d,max_steps=1_int64);call check(d%code/=0,'gather program budget enforced')
 print *, 'PASS: column gather native checks:',checks
contains
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d);call check(d%code==0,'parse column fixture')
  call verify_frontend(text,p,d);call check(d%code==0,'bind column fixture')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *, 'FAIL: ',label,' mutation=',j
  if(allocated(d%message))print *,d%message
  error stop 1
 end subroutine
end program
