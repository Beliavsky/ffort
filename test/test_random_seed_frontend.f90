! SPDX-License-Identifier: MIT
program test_random_seed_frontend
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl//'integer::n,m,a(2),b(2),iadd'//nl// &
 'a=7'//nl//'iadd=3'//nl//'call random_seed(size=n)'//nl//'call random_seed(size=m)'//nl// &
 'call random_seed(put=a+iadd)'//nl//'call random_seed(get=b)'//nl//'end program'
 character(*),parameter::intrinsic_source='program p'//nl//'integer::a(2)'//nl// &
 'a=7'//nl//'call random_seed(put=abs(a)+1)'//nl//'end program'
 character(*),parameter::paren_source='program p'//nl//'integer::a(2)'//nl// &
 'a=7'//nl//'call random_seed(put=(a))'//nl//'end program'
 character(*),parameter::bare_source='program p'//nl//'integer::a(2)'//nl// &
 'a=7'//nl//'call random_seed(put=a)'//nl//'end program'
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::diag
 integer::checks=0,j,k,pc,pc2,pp,pg,e,e2,root,left,right
 call compile(source)
 call execute_program(p,diag);call expect(diag%code==0,'controls execute')
 healthy=p;pc=0;pc2=0;pp=0;pg=0
 do j=1,p%nc
  if(p%code(j)%op/=op_random_seed)cycle
  if(p%code(j)%items(1)>0)then
   if(pc==0)then
    pc=j
   else
    pc2=j
   endif
  endif
  if(p%code(j)%items(2)>0)pp=j
  if(p%code(j)%items(3)>0)pg=j
 enddo
 call expect(min(pc,pc2,pp,pg)>0,'control calls located')
 e=p%code(pc)%items(1);e2=p%code(pc2)%items(1)
 root=p%code(pp)%items(2);left=p%expressions(root)%left;right=p%expressions(root)%right
 do k=1,24
  bad=p
  select case(k)
  case(1);bad%code(pc)%items(1)=0
  case(2);bad%code(pc)%items=[0,e,0]
  case(3);bad%code(pc)%items(1)=e2
  case(4);bad%expressions(e)%symbol=p%expressions(e2)%symbol
  case(5);bad%expressions(e)%line=p%expressions(e2)%line
  case(6);bad%expressions(e)%column=bad%expressions(e)%column+1
  case(7);bad%code(pc)%column=bad%code(pc)%column+1
  case(8);bad%code(pc)%line=bad%code(pc2)%line
  case(9);bad%code(pc)%d=1
  case(10);bad%code(pc)%statement_label=12
  case(11);bad%code(pc)%err_expr=e
  case(12);bad%code(pc)%items=[e]
  case(13);deallocate(bad%code(pc)%items)
  case(14);bad%expressions(e)%parenthesized=.true.
  case(15);bad%expressions(e)%scope=1
  case(16);bad%expressions(e)%real_kind=8
  case(17);bad%expressions(e)%left=e
  case(18);bad%expressions(bad%code(pg)%items(3))%rank=2
  case(19);bad%symbols(bad%expressions(e)%symbol)%is_parameter=.true.
  case(20);bad%expressions(root)%column=bad%expressions(left)%column
  case(21);bad%expressions(left)%column=bad%expressions(right)%column
  case(22);bad%expressions(right)%line=bad%expressions(e)%line
  case(23);bad%code(pp)%items(2)=bad%code(pg)%items(3)
  case(24);bad%code(pc)%items(3)=bad%code(pg)%items(3)
  end select
  diag=diagnostic_t();call verify_frontend(source,bad,diag)
  call expect(diag%code/=0,'control metadata/source mutation rejected')
 enddo
 call compile(paren_source)
 do j=1,p%nc
  if(p%code(j)%op==op_random_seed)pp=j
 enddo
 root=p%code(pp)%items(2);bad=p;bad%expressions(root)%parenthesized=.false.
 diag=diagnostic_t();call verify_frontend(paren_source,bad,diag)
 call expect(diag%code/=0,'parenthesized PUT cannot become bare snapshot')
 call compile(bare_source)
 do j=1,p%nc
  if(p%code(j)%op==op_random_seed)pp=j
 enddo
 root=p%code(pp)%items(2);bad=p;bad%expressions(root)%parenthesized=.true.
 diag=diagnostic_t();call verify_frontend(bare_source,bad,diag)
 call expect(diag%code/=0,'bare PUT cannot become parenthesized expression')
 call compile(intrinsic_source)
 call execute_program(p,diag);call expect(diag%code==0,'intrinsic PUT subtree executes')
 do j=1,p%nc
  if(p%code(j)%op==op_random_seed)pp=j
 enddo
 root=p%code(pp)%items(2);left=p%expressions(root)%left;right=p%expressions(root)%right
 bad=p;bad%expressions(left)%column=bad%expressions(root)%column
 diag=diagnostic_t();call verify_frontend(intrinsic_source,bad,diag)
 call expect(diag%code/=0,'nested intrinsic occurrence mutation rejects')
 bad=p;bad%expressions(right)%column=bad%expressions(root)%column
 diag=diagnostic_t();call verify_frontend(intrinsic_source,bad,diag)
 call expect(diag%code/=0,'literal occurrence mutation rejects')
 call compile('program p'//nl//'call random_seed()'//nl//'call random_seed'//nl//'end program')
 do j=1,p%nc
  if(p%code(j)%op==op_random_seed)call expect(.not.allocated(p%code(j)%items),'legacy noarg representation')
 enddo
 call execute_program(p,diag);call expect(diag%code==0,'legacy noarg execution')
 call compile('program p'//nl//'integer::n'//nl//'call random_seed( &'//nl//' size=n)'//nl//'end program')
 call execute_program(p,diag);call expect(diag%code==0,'continued keyword output')
 call compile('program p'//nl//'call f()'//nl//'contains'//nl//'subroutine f(n,a,b)'//nl// &
 'integer,optional,intent(out)::n,b(:)'//nl//'integer,optional,intent(in)::a(:)'//nl// &
 'call random_seed(size=n,put=a,get=b)'//nl//'end subroutine'//nl//'end program')
 call execute_program(p,diag);call expect(diag%code==0,'absent optional controls reset')
 call compile('program p'//nl//'integer::n'//nl//'integer,allocatable::a(:),b(:)'//nl// &
 'call random_seed(size=n,put=a,get=b)'//nl//'if(n/=1)error stop 1'//nl//'end program')
 call execute_program(p,diag);call expect(diag%code==0,'unallocated whole controls absent beside SIZE')
 call compile('program p'//nl//'integer::x'//nl//'call random_seed(x)'//nl// &
 'if(x/=17)error stop 1'//nl//'contains'//nl//'subroutine random_seed(x)'//nl// &
 'integer,intent(out)::x'//nl//'x=17'//nl//'end subroutine'//nl//'end program')
 call expect(all(p%code(:p%nc)%op/=op_random_seed),'user procedure shadow keeps CALL')
 call execute_program(p,diag);call expect(diag%code==0,'user shadow executes')
 call reject_source('program p'//nl//'integer::n'//nl//'call random_seed(size=(n))'//nl//'end program')
 call reject_source('program p'//nl//'integer::n'//nl//'call random_seed(size=n,size=n)'//nl//'end program')
 call reject_source('program p'//nl//'contains'//nl//'pure subroutine f()'//nl// &
 'call random_seed()'//nl//'end subroutine'//nl//'end program')
 diag=diagnostic_t();call execute_program(healthy,diag);call expect(diag%code==0,'healthy retry')
 print *,'PASS: RANDOM_SEED frontend checks:',checks
contains
 subroutine compile(text)
 character(*),intent(in)::text
 diag=diagnostic_t();call parse_subset(text,p,diag)
 call expect(diag%code==0,'parse fixture')
 call verify_frontend(text,p,diag);call expect(diag%code==0,'bind fixture')
 end subroutine
 subroutine reject_source(text)
 character(*),intent(in)::text
 diag=diagnostic_t();call parse_subset(text,bad,diag);call expect(diag%code/=0,'invalid source rejects')
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED: ',label,' mutation=',k
 if(allocated(diag%message))print *,diag%message
 error stop 1
 end subroutine
end program
