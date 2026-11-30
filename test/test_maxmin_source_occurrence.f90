! SPDX-License-Identifier: MIT
program test_maxmin_source_occurrence
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source= &
 'program p'//nl // &
 'integer(4),parameter::a(2,3,4)=reshape([ &'//nl // &
 '-7_4,0_4,7_4,14_4,-8_4,-1_4, &'//nl // &
 '6_4,13_4,-9_4,-2_4,5_4,12_4, &'//nl // &
 '-10_4,-3_4,4_4,11_4,-11_4,-4_4, &'//nl // &
 '3_4,10_4,-12_4,-5_4,2_4,9_4 &'//nl // &
 '],[2,3,4])'//nl // &
 'print *,maxval(a,mask=reshape([ &'//nl // &
 '.true.,.false.,.true.,.true.,.false.,.true., &'//nl // &
 '.true.,.false.,.true.,.true.,.false.,.true., &'//nl // &
 '.true.,.false.,.true.,.true.,.false.,.true., &'//nl // &
 '.true.,.false.,.true.,.true.,.false.,.true. &'//nl // &
 '],[2,3,4]))'//nl // &
 'end program'//nl
 character(:),allocatable::shared_source,op
 integer::start,pos,case_id
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::a,b,i,j,k,left,right,constructor,checks
 checks=0
 call parse_subset(source,p,d)
 call expect(d%code==0,'multiline fixture parse')
 call verify_frontend(source,p,d)
 call expect(d%code==0,'multiline fixture frontend')
 a=0;b=0
 do i=1,p%ne
  if(p%expressions(i)%kind/=ex_literal.or.p%expressions(i)%typ/=ty_logical)cycle
  do j=i+1,p%ne
   if(p%expressions(j)%kind/=ex_literal.or.p%expressions(j)%typ/=ty_logical)cycle
   if(p%expressions(i)%column/=p%expressions(j)%column.or. &
      p%expressions(i)%line==p%expressions(j)%line)cycle
   if(p%expressions(i)%value%l.neqv.p%expressions(j)%value%l)cycle
   a=i;b=j;exit
  enddo
  if(a>0)exit
 enddo
 call expect(a>0.and.b>0,'same-value same-column distinct occurrences found')
 bad=p;bad%expressions(a)%line=p%expressions(b)%line
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'copied physical occurrence rejected')
 bad=p;bad%expressions(a)%line=p%expressions(b)%line;bad%expressions(b)%line=p%expressions(a)%line
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'swapped physical occurrences rejected')
 constructor=0;left=0;right=0
 do i=1,p%ne
  if(p%expressions(i)%kind/=ex_constructor.or..not.allocated(p%expressions(i)%args))cycle
  left=0;right=0
  do j=1,size(p%expressions(i)%args)
   if(p%expressions(i)%args(j)==a)left=j
   if(p%expressions(i)%args(j)==b)right=j
  enddo
  if(left>0.and.right>0)then
   constructor=i;exit
  endif
 enddo
 call expect(constructor>0,'constructor positions found')
 bad=p;bad%expressions(constructor)%args(left)=b;bad%expressions(constructor)%args(right)=a
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'same-value constructor occurrence swap rejected')
 bad=p;bad%expressions(constructor)%args(right)=a
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'duplicated same-value occurrence reference rejected')
 k=0
 do j=1,size(p%expressions(constructor)%args)
  i=p%expressions(constructor)%args(j)
  if(p%expressions(i)%value%l.neqv.p%expressions(a)%value%l)then
   k=j;exit
  endif
 enddo
 call expect(k>0,'different-value source occurrence found')
 bad=p;i=bad%expressions(constructor)%args(k)
 bad%expressions(constructor)%args(k)=a;bad%expressions(constructor)%args(left)=i
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,'different-value constructor occurrence swap rejected')
 do case_id=1,5
  select case(case_id)
  case(1);op='sum'
  case(2);op='product'
  case(3);op='count'
  case(4);op='any'
  case(5);op='all'
  end select
  start=index(source,'maxval')
  if(case_id<=2)then
   shared_source=source(:start-1)//op//source(start+6:)
  else
   pos=index(source,',mask=')+6
   shared_source=source(:start-1)//op//'('//source(pos:)
  endif
  d=diagnostic_t();call parse_subset(shared_source,bad,d)
  call expect(d%code==0,'shared-helper '//op//' multiline parse')
  call verify_frontend(shared_source,bad,d)
  call expect(d%code==0,'shared-helper '//op//' multiline source')
 enddo
 shared_source='program p'//nl//'integer,parameter::a(2,3,4)=1'//nl// &
  'print *,maxval(a, &'//nl//'               reshape([.true.],[2,3,4],pad=[.true.]))'//nl//'end program'
 d=diagnostic_t();call parse_subset(shared_source,bad,d)
 call expect(d%code==0,'callee/argument coordinate collision parse')
 call verify_frontend(shared_source,bad,d)
 call expect(d%code==0,'callee/argument coordinate collision source')
 print *,checks,' source occurrence checks passed'   
contains
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 if(.not.ok)then
  print *,'FAIL: ',label
  if(allocated(d%message))print *,d%message
  stop 1
 endif
 checks=checks+1
 end subroutine
end program
