! SPDX-License-Identifier: MIT
program test_continue_column_frontend
 use iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::a(2,3),b(2,2),c(2,2),ix(2)'//nl// &
  'a=reshape([1,2,3,4,5,6],[2,3])'//nl//'ix=[3,1]'//nl//'continue'//nl// &
  'b=a(:,pack(ix,ix>0))'//nl//'c=a(:,pack(ix,ix>0))'//nl//'continue'//nl// &
  'if(any(b/=reshape([5,6,1,2],[2,2])))error stop 1'//nl//'end program'
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::d
 integer::checks=0,j,k,pc,pc2,g,g2,sel,sel2
 call compile(source)
 call execute_program(p,d)
 call expect(d%code==0,'column gather with PACK and CONTINUE executes')
 healthy=p;pc=0;pc2=0;g=0;g2=0
 do j=1,p%nc
  if(p%code(j)%op/=op_continue)cycle
  if(pc==0)then
   pc=j
  else
   pc2=j
  endif
 enddo
 do j=1,p%ne
  if(p%expressions(j)%kind/=ex_gather_rows)cycle
  if(g==0)then
   g=j
  else
   g2=j
  endif
 enddo
 call expect(min(pc,pc2,g,g2)>0,'distinct source occurrences located')
 sel=p%expressions(g)%left2;sel2=p%expressions(g2)%left2
 do k=1,16
  bad=p
  select case(k)
  case(1);bad%code(pc)%a=1
  case(2);bad%code(pc)%target=pc2
  case(3);bad%code(pc)%statement_label=100000
  case(4);bad%code(pc)%err_expr=1
  case(5);bad%code(pc)%err_target=pc2
  case(6);allocate(bad%code(pc)%items(0))
  case(7);bad%code(pc)%format='(i0)'
  case(8);bad%code(pc)%advance_mode=1
  case(9);bad%code(pc)%symbol=1
  case(10);bad%code(pc)%b=1
  case(11);bad%code(pc)%c=1
  case(12);bad%code(pc)%d=1
  case(13);bad%code(pc)%generic_id=1
  case(14);bad%code(pc)%construct_name='x'
  case(15);bad%code(pc)%scope=-1
  case(16);bad%code(pc)%lexical_block=-1
  end select
  call expect(.not.valid_continue(bad%code(pc)),'CONTINUE schema rejects unexpected payload')
  d=diagnostic_t();call verify_frontend(source,bad,d)
  call expect(d%code/=0,'CONTINUE metadata mutation rejected by adapter')
 enddo
 bad=p;bad%code(pc)%line=bad%code(pc2)%line
 call reject('CONTINUE source coordinate copy')
 bad=p;bad%code(pc)%column=bad%code(pc)%column+1
 call reject('CONTINUE source keyword position')
 do k=1,16
  bad=p
  associate(e=>bad%expressions(g))
  select case(k)
  case(1);e%rank=1
  case(2);e%extent=4
  case(3);e%dims=[2_int64,2_int64,0_int64]
  case(4);e%left=sel;e%left2=0;e%triplet=[.false.,.true.,.false.]
  case(5);e%left2=0
  case(6);e%left2=g
  case(7);e%right=sel
  case(8);e%stride=sel
  case(9);e%left3=sel
  case(10);e%character_len=1
  case(11);e%typ=ty_logical
  case(12);e%real_kind=16
  case(13);e%line=p%expressions(g2)%line;e%column=p%expressions(g2)%column
  case(14);e%left2=sel2
  case(15);bad%expressions(sel)%line=p%expressions(sel2)%line
  case(16);bad%expressions(sel)%rank=2
  end select
  end associate
  call reject('column gather metadata or source mutation')
 enddo
 call compile('program p'//nl//'integer::continue'//nl//'continue=3'//nl// &
  'if(continue/=3)error stop 1'//nl//'continue'//nl//'end program')
 call execute_program(p,d)
 call expect(d%code==0,'CONTINUE identifier assignment distinct from no-op')
 call compile('program p'//nl//'if(f()/=1)error stop 1'//nl//'contains'//nl// &
  'pure integer function f()result(r)'//nl//'continue'//nl//'r=1'//nl//'end function'//nl//'end program')
 call execute_program(p,d)
 call expect(d%code==0,'bare CONTINUE remains valid in PURE function')
 call parse_subset('program p'//nl//'10 continue'//nl//'end program',bad,d)
 call expect(d%code/=0,'labeled CONTINUE not added')
 d=diagnostic_t();call execute_program(healthy,d)
 call expect(d%code==0,'healthy retry after source mutations')
 print *, 'PASS: CONTINUE and column gather frontend checks:',checks
contains
 subroutine compile(text)
 character(*),intent(in)::text
 d=diagnostic_t();call parse_subset(text,p,d)
 call expect(d%code==0,'parse fixture')
 call verify_frontend(text,p,d)
 call expect(d%code==0,'bind fixture')
 end subroutine
 subroutine reject(label)
 character(*),intent(in)::label
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,label)
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED: ',label,' mutation=',k
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
