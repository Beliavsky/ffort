! SPDX-License-Identifier: MIT
program test_matrix_gather_actual_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 character(:),allocatable::source,decl,sel
 integer::checks=0,j,k,g,child,proc,dummy,sym
 do k=1,4
  select case(k)
  case(1);decl='integer'
  case(2);decl='integer(8)'
  case(3);decl='real'
  case(4);decl='real(8)'
  end select
  source='program p'//nl//decl//'::a(-1:1,4:5),b(3,3)'//nl//'integer::idx(3)'//nl// &
   'a=reshape([1,2,3,4,5,6],[3,2])'//nl//'idx=[5,4,5]'//nl//'call take(a(:,idx),b)'//nl// &
   'if(any(b/=reshape([4,5,6,1,2,3,4,5,6],[3,3])))error stop 1'//nl// &
   'contains'//nl//'subroutine take(x,y)'//nl//decl//',intent(in)::x(:,:)'//nl// &
   decl//',intent(out)::y(:,:)'//nl//'y=x'//nl//'end subroutine'//nl//'end program'
  call compile(source);call execute_program(p,d);call check(d%code==0,'bare matrix input order duplicates bounds and kind')
 enddo
 base=p;g=gather(p);child=p%expressions(g)%left2;proc=1;dummy=p%procedures(proc)%args(1)
 call check(bare_gather_input(p,g,dummy),'rank2 numeric readonly association admitted')
 do k=1,32
  q=base
  associate(e=>q%expressions(g))
  select case(k)
  case(1);e%rank=1
  case(2);e%extent=0
  case(3);e%dims=0
  case(4);e%typ=ty_logical
  case(5);e%real_kind=16
  case(6);e%left2=0
  case(7);e%left=child
  case(8);e%right=child
  case(9);e%stride=child
  case(10);e%right2=child
  case(11);e%stride2=child
  case(12);e%left3=child
  case(13);e%right3=child
  case(14);e%stride3=child
  case(15);e%third=child
  case(16);e%triplet=.true.
  case(17);allocate(e%args(0))
  case(18);e%op='forged'
  case(19);e%length_expr=child
  case(20);e%generic_id=1
  case(21);e%bound_type=1
  case(22);e%bound_binding=1
  case(23);e%intrinsic_mask=1
  case(24);e%character_len=1
  case(25);q%symbols(e%symbol)%is_pointer=.true.
  case(26);q%symbols(e%symbol)%rank=3
  case(27);e%symbol=0
  case(28);e%symbol=q%ns+1
  case(29);q%expressions(child)%typ=ty_real
  case(30);q%expressions(child)%rank=0
  case(31);e%left2=g
  case(32);e%left2=q%ne+1
  end select
  end associate
  d=diagnostic_t();call verify_frontend(source,q,d);call check(d%code/=0,'adapter rejects malformed matrix actual')
  d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'runtime rejects malformed matrix actual')
 enddo
 do k=1,12
  q=base
  select case(k)
  case(1);q%symbols(dummy)%is_dummy=.false.
  case(2);q%symbols(dummy)%dummy_intent=0
  case(3);q%symbols(dummy)%dummy_intent=2
  case(4);q%symbols(dummy)%dummy_intent=3
  case(5);q%symbols(dummy)%is_pointer=.true.
  case(6);q%symbols(dummy)%is_allocatable=.true.
  case(7);q%symbols(dummy)%is_target=.true.
  case(8);q%symbols(dummy)%is_class=.true.
  case(9);q%symbols(dummy)%assumed_shape=.false.
  case(10);q%symbols(dummy)%rank=1
  case(11);q%symbols(dummy)%real_kind=4
  case(12);q%expressions(g)%rank=3
  end select
  call check(.not.bare_gather_input(q,g,dummy),'ineligible matrix dummy rejected')
  d=diagnostic_t();call execute_program(q,d);call check(d%code/=0,'runtime rejects ineligible matrix binding')
 enddo
 q=base;deallocate(q%expressions);allocate(q%expressions(0:base%ne-1));q%expressions=base%expressions(:base%ne)
 call check(.not.bare_gather_input(q,1,dummy),'combined helper rejects noncanonical expression lowerbound')
 q=base;deallocate(q%symbols);allocate(q%symbols(0:base%ns-1));q%symbols=base%symbols(:base%ns)
 call check(.not.bare_gather_input(q,g,1),'combined helper rejects noncanonical symbol lowerbound')
 do k=1,3
  select case(k)
  case(1);sel='a([2,1],:)'
  case(2);sel='a(:,[3,1])'
  case(3);sel='a([2,1],[3,1])'
  end select
  source='program p'//nl//'integer::a(2,3)'//nl//'a=reshape([1,2,3,4,5,6],[2,3])'//nl// &
   'call take('//sel//')'//nl//'contains'//nl//'subroutine take(x)'//nl//'integer,intent(in)::x(:,:)'//nl
  if(k==1)source=source//'if(any(x/=reshape([2,1,4,3,6,5],[2,3])))error stop 1'//nl
  if(k==2)source=source//'if(any(x/=reshape([5,6,1,2],[2,2])))error stop 1'//nl
  if(k==3)source=source//'if(any(x/=reshape([6,5,2,1],[2,2])))error stop 1'//nl
  source=source//'end subroutine'//nl//'end program'
  call compile(source);call execute_program(p,d);call check(d%code==0,'row column and dual vector matrix inputs')
 enddo
 source='program p'//nl//'real(8),allocatable::a(:,:),b(:,:)'//nl//'integer::idx(3)'//nl// &
  'allocate(a(2,3))'//nl//'a=reshape([1,2,3,4,5,6],[2,3])'//nl//'idx=[3,0,1]'//nl// &
  'call copy(a(:,pack(idx,idx>0)),b)'//nl// &
  'if(any(b/=reshape([5,6,1,2],[2,2])))error stop 1'//nl// &
  'call copy(a(:,pack(idx,idx<0)),b)'//nl//'if(size(b)/=0.or.size(b,1)/=2)error stop 2'//nl// &
  'contains'//nl//'subroutine copy(x,y)'//nl//'real(8),intent(in)::x(:,:)'//nl// &
  'real(8),allocatable,intent(out)::y(:,:)'//nl//'allocate(y(size(x,1),size(x,2)))'//nl// &
  'y=x'//nl//'end subroutine'//nl//'end program'
 call compile(source);call execute_program(p,d);call check(d%code==0,'PACK and empty matrix actual into separate allocatable output')
 source='module m'//nl//'integer::ticks(1)=0'//nl//'contains'//nl//'function tick() result(r)'//nl// &
  'integer::r'//nl//'ticks(1)=ticks(1)+1'//nl//'r=1'//nl//'end function'//nl// &
  'function indices() result(r)'//nl//'integer::r(3)'//nl//'r=[3,1,3]*tick()'//nl//'end function'//nl// &
  'subroutine take(x)'//nl//'integer,intent(in)::x(:,:)'//nl// &
  'if(any(x/=reshape([5,6,1,2,5,6],[2,3])))error stop 1'//nl//'end subroutine'//nl//'end module'//nl// &
  'program p'//nl//'use m'//nl//'integer::a(2,3)'//nl//'a=reshape([1,2,3,4,5,6],[2,3])'//nl// &
  'call take(a(:,indices()))'//nl//'if(ticks(1)/=1)error stop 2'//nl//'end program'
 call compile(source);call execute_program(p,d);call check(d%code==0,'vector function evaluated once before readonly call')
 do k=1,2
  if(k==1)then
   sel='[2,1]'
  else
   sel='pack([1,2],[.false.,.false.])'
  endif
  source='program p'//nl//'integer,allocatable::a(:,:)'//nl//'allocate(a(2,2))'//nl//'a=7'//nl// &
   'call copy((a(:,'//sel//')),a)'//nl//'contains'//nl//'subroutine copy(x,y)'//nl// &
   'integer,intent(in)::x(:,:)'//nl//'integer,allocatable,intent(out)::y(:,:)'//nl// &
   'allocate(y(size(x,1),size(x,2)))'//nl//'y=x'//nl//'end subroutine'//nl//'end program'
  call compile(source);call execute_program(p,d);call check(d%code==0,'parenthesized independent snapshot retained')
  q=p;g=gather(q);q%expressions(g)%parenthesized=.false.
  d=diagnostic_t();call execute_program(q,d)
  call check(d%code/=0.and.index(d%message,'bare numeric gather base overlaps a writable actual')>0, &
   'bare matrix reserves whole base even empty before allocatable OUT')
 enddo
 source='module m'//nl//'integer::a(2,2)=7'//nl//'contains'//nl//'subroutine take(x)'//nl// &
  'integer,intent(in)::x(:,:)'//nl//'a=9'//nl//'if(any(x/=7))error stop 1'//nl// &
  'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
  'call take((a(:,[1])))'//nl//'end program'
 call compile(source);call execute_program(p,d);call check(d%code==0,'parenthesized module matrix snapshot')
 q=p;g=gather(q);q%expressions(g)%parenthesized=.false.
 d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0.and.index(d%message,'module actual conflicts')>0,'bare matrix retains transitive module base identity')
 source='module m'//nl//'contains'//nl//'subroutine outer()'//nl//'integer::a(2,2)'//nl//'a=7'//nl// &
  'call take((a(:,[1])))'//nl//'contains'//nl//'subroutine take(x)'//nl// &
  'integer,intent(in)::x(:,:)'//nl//'a=9'//nl//'if(any(x/=7))error stop 1'//nl// &
  'end subroutine'//nl//'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
  'call outer()'//nl//'end program'
 call compile(source);call execute_program(p,d);call check(d%code==0,'parenthesized live-host matrix snapshot')
 q=p;g=gather(q);q%expressions(g)%parenthesized=.false.
 d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0.and.index(d%message,'module actual conflicts')>0,'bare matrix retains live-host base identity')
 source='program p'//nl//'integer,target::a(2,3)'//nl//'integer::b(2,2)'//nl// &
  'a=reshape([1,2,3,4,5,6],[2,3])'//nl//'call forward(a,b)'//nl// &
  'if(any(b/=reshape([5,6,1,2],[2,2])))error stop 1'//nl//'contains'//nl// &
  'subroutine forward(x,y)'//nl//'integer,intent(in)::x(:,:)'//nl//'integer,intent(out)::y(:,:)'//nl// &
  'call take(x(:,[3,1]),y)'//nl//'end subroutine'//nl//'subroutine take(x,y)'//nl// &
  'integer,intent(in)::x(:,:)'//nl//'integer,intent(out)::y(:,:)'//nl//'y=x'//nl// &
  'end subroutine'//nl//'end program'
 call compile(source);call execute_program(p,d);call check(d%code==0,'TARGET base through assumed-shape readonly forwarding')
 source='program p'//nl//'integer::a(2,2)'//nl//'a=reshape([1,2,3,4],[2,2])'//nl// &
  'call forward(a)'//nl//'contains'//nl//'subroutine forward(z)'//nl// &
  'integer,intent(inout)::z(:,:)'//nl//'call copy((z(:,[1])),z(:,2:2))'//nl//'end subroutine'//nl// &
  'subroutine copy(x,y)'//nl//'integer,intent(in)::x(:,:)'//nl//'integer,intent(out)::y(:,:)'//nl// &
  'y=x'//nl//'end subroutine'//nl//'end program'
 call compile(source);call execute_program(p,d);call check(d%code==0,'forwarded parenthesized snapshot with disjoint output section')
 q=p;g=gather(q);q%expressions(g)%parenthesized=.false.
 d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0.and.index(d%message,'bare numeric gather base overlaps a writable actual')>0, &
  'forwarded disjoint vector still reserves entire underlying base')
 source='program p'//nl//'integer::a(2,2)'//nl//'integer,allocatable::b(:,:)'//nl// &
  'a=1'//nl//'allocate(b(1,1))'//nl//'b=77'//nl//'call copy(a(:,[99]),b)'//nl// &
  'contains'//nl//'subroutine copy(x,y)'//nl//'integer,intent(in)::x(:,:)'//nl// &
  'integer,allocatable,intent(out)::y(:,:)'//nl//'error stop "callee entered"'//nl// &
  'end subroutine'//nl//'end program'
 call compile(source);call execute_program(p,d)
 call check(d%code/=0.and.index(d%message,'vector row index out of bounds')>0,'out-of-bounds gather rejected before OUT callee entry')
 d=diagnostic_t();call execute_program(base,d,max_steps=1_int64)
 call check(d%code/=0.and.index(d%message,'execution step limit exceeded')>0,'shared work budget retained')
 d=diagnostic_t();call execute_program(base,d);call check(d%code==0,'fresh call succeeds after failed work budget')
 source='program p'//nl//'integer::a(2,2)'//nl//'integer,allocatable::b(:,:)'//nl// &
  'a=1'//nl//'allocate(b(1,1))'//nl//'b=77'//nl//'call copy(x=a(:,[99]),y=b)'//nl// &
  'contains'//nl//'subroutine copy(y,x)'//nl//'integer,intent(in)::x(:,:)'//nl// &
  'integer,allocatable,intent(out)::y(:,:)'//nl//'error stop "callee entered"'//nl// &
  'end subroutine'//nl//'end program'
 call compile(source);call execute_program(p,d)
 call check(d%code/=0.and.index(d%message,'vector row index out of bounds')>0, &
  'keyword-reordered OUT-first bounds error occurs before callee entry')
 source='program p'//nl//'integer,allocatable::a(:,:)'//nl//'allocate(a(2,2))'//nl//'a=7'//nl// &
  'call copy(x=(a(:,[1])),y=a)'//nl//'contains'//nl//'subroutine copy(y,x)'//nl// &
  'integer,intent(in)::x(:,:)'//nl//'integer,allocatable,intent(out)::y(:,:)'//nl// &
  'allocate(y(size(x,1),size(x,2)))'//nl//'y=x'//nl//'end subroutine'//nl//'end program'
 call compile(source);call execute_program(p,d);call check(d%code==0,'keyword OUT-first snapshot still succeeds')
 q=p;g=gather(q);q%expressions(g)%parenthesized=.false.
 d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0.and.index(d%message,'bare numeric gather base overlaps a writable actual')>0, &
  'keyword OUT-first alias rejection before callee entry')
 print *,'PASS: matrix gather actual runtime checks:',checks
contains
 integer function gather(prog) result(index)
 type(program_t),intent(in)::prog
 integer::i
 index=0
 do i=1,prog%ne
  if(prog%expressions(i)%kind==ex_gather_rows)index=i
 enddo
 end function
 subroutine compile(text)
 character(*),intent(in)::text
 d=diagnostic_t();call parse_subset(text,p,d)
 if(d%code/=0)print *,d%message
 call check(d%code==0,'parse source')
 call verify_frontend(text,p,d)
 if(d%code/=0)print *,d%message
 call check(d%code==0,'bind source')
 end subroutine
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
 print *,'FAIL ',checks,': ',label
 if(allocated(d%message))print *,d%message
 stop 1
 endif
 end subroutine
end program
