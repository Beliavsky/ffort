! SPDX-License-Identifier: MIT
program test_matrix_gather_actual_frontend
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='module m'//nl//'interface take'//nl// &
 'module procedure take_i,take_r'//nl//'end interface'//nl//'contains'//nl// &
 'subroutine take_i(v,dest)'//nl//'integer,intent(in)::v(:,:)'//nl// &
 'integer,intent(out)::dest(:,:)'//nl//'dest=v'//nl//'end subroutine'//nl// &
 'subroutine take_r(v,dest)'//nl//'real,intent(in)::v(:,:)'//nl// &
 'real,intent(out)::dest(:,:)'//nl//'dest=v'//nl//'end subroutine'//nl//'end module'//nl// &
 'program p'//nl//'use m'//nl//'integer::a(2,3),b(2,3),idx(3)'//nl// &
 'a=reshape([1,2,3,4,5,6],[2,3])'//nl//'idx=[3,1,3]'//nl// &
 'call take(dest=b,v=a(:,pack(idx,idx>0)))'//nl// &
 'if(any(b/=reshape([5,6,1,2,5,6],[2,3])))error stop 1'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::checks=0,k,j,g,sel,dummy,pc
 call parse_subset(source,p,d);call check(d%code==0,'generic column PACK parse')
 call verify_frontend(source,p,d);call check(d%code==0,'generic keyword source mapping')
 call execute_program(p,d);call check(d%code==0,'gathered matrix values')
 g=0;pc=0
 do j=1,p%ne
 if(p%expressions(j)%kind==ex_gather_rows)g=j
 enddo
 do j=1,p%nc
 if(p%code(j)%op==op_call)pc=j
 enddo
 call check(g>0.and.pc>0,'gather and CALL found')
 dummy=p%procedures(p%code(pc)%symbol)%args(1);sel=p%expressions(g)%left2
 call check(.not.p%expressions(g)%parenthesized.and.bare_gather_input(p,g,dummy),'bare numeric matrix gate')
 do k=1,18
 bad=p
 select case(k)
 case(1);bad%expressions(g)%parenthesized=.true.
 case(2);bad%expressions(g)%rank=1
 case(3);bad%expressions(g)%real_kind=8
 case(4);bad%expressions(g)%triplet=[.false.,.true.,.false.]
 case(5);bad%expressions(g)%left2=0
 case(6);bad%expressions(g)%column=bad%expressions(sel)%column
 case(7);bad%expressions(sel)%column=bad%expressions(g)%column
 case(8);bad%expressions(g)%dims=[2_int64,3_int64,1_int64]
 case(9);bad%expressions(g)%extent=6
 case(10);bad%symbols(dummy)%dummy_intent=2
 case(11);bad%symbols(dummy)%dummy_intent=3
 case(12);bad%symbols(dummy)%is_target=.true.
 case(13);bad%symbols(dummy)%is_pointer=.true.
 case(14);bad%symbols(dummy)%is_allocatable=.true.
 case(15);bad%symbols(dummy)%assumed_shape=.false.
 case(16);bad%code(pc)%items=[bad%code(pc)%items(2),bad%code(pc)%items(1)]
 case(17);bad%code(pc)%generic_id=0
 case(18);bad%expressions(g)%value%i=1
 end select
 d=diagnostic_t();call verify_frontend(source,bad,d);call check(d%code/=0,'hostile gathered actual rejects')
 enddo
 bad=p;bad%expressions(g)%parenthesized=.true.
 d=diagnostic_t();call execute_program(bad,d);call check(d%code==0,'runtime independent parenthesized snapshot remains valid')
 d=diagnostic_t();call verify_frontend(source,p,d);call check(d%code==0,'binding retry')
 call execute_program(p,d);call check(d%code==0,'execution retry')
 print *,'PASS: matrix gather actual frontend checks:',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED ',checks,label,' mutation',k
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
