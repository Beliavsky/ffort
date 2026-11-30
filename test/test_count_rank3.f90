program test_count_rank3
 use iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:evaluate_constant_array,evaluate_constant,execute_program
 implicit none
 type(program_t)::p
 type(diagnostic_t)::d
 type(value_t),allocatable::values(:)
 type(value_t)::v
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::src,expr
 character(30)::suffix
 integer::checks,dim,kind,i,j,k,e,root,a,m,mode,sym,roots(2),want,c(3),q,args(3)
 checks=0
 do kind=4,8,4
 do dim=0,3
  write(suffix,'(a,i0,a)')',kind=',kind,')'
  if(dim>0)write(suffix,'(a,i0,a,i0,a)')',dim=',dim,',kind=',kind,')'
  expr='count(reshape([.true.,.false.,.true.,.false.,.false.],[2,3,4])'//trim(suffix)
  ! Supply cyclic PAD explicitly; SOURCE alone cannot fill 24 elements.
  expr='count(reshape([.true.,.false.,.true.,.false.,.false.],[2,3,4],pad=[.true.,.false.])'//trim(suffix)
  src='program p'//nl//'print *,'//expr//nl//'end program'
  call parse_subset(src,p,d);call expect(d%code==0,'oracle parse')
  call verify_frontend(src,p,d);call expect(d%code==0,'oracle adapter')
  root=p%code(1)%items(1)
  if(dim==0)then
   call evaluate_constant(p,root,v,d);call expect(d%code==0,'total evaluate')
   call expect(v%i==12.and.v%real_kind==kind,'total oracle')
  else
   call evaluate_constant_array(p,root,values,d);call expect(d%code==0,'DIM evaluate')
   do i=1,size(values)
    want=0
    do k=0,23
     c=[mod(k,2),mod(k/2,3),k/6];q=0
     select case(dim)
     case(1);q=c(2)+3*c(3)
     case(2);q=c(1)+2*c(3)
     case(3);q=c(1)+2*c(2)
     end select
     if(q/=i-1)cycle
     if(k==0.or.k==2.or.(k>=5.and.mod(k-5,2)==0))want=want+1
    end do
    call expect(values(i)%i==want.and.values(i)%real_kind==kind,'DIM exact oracle')
   end do
  endif
 enddo
 enddo
 do mode=1,4
 do m=0,31
  expr='count(reshape([.true.],[2,3,4],pad=[.false.]),dim=2,kind=8)'
  if(mode==2)expr='kind('//expr//')'
  if(mode==3)expr='shape('//expr//')'
  if(mode==4)expr='shape(count(reshape([.true.],[0,3,4]),dim=2,kind=8))'
  src='program p'//nl//'print *,'//expr//nl//'end program'
  call parse_subset(src,p,d);call expect(d%code==0,'mutation parse')
  e=0
  do j=1,p%ne
   if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='count')e=j
  enddo
  call expect(e>0,'COUNT identity');a=p%expressions(e)%args(1)
  select case(m)
  case(1);p%expressions(e)%rank=1
  case(2);p%expressions(e)%dims(1)=2
  case(3);p%expressions(e)%extent=8
  case(4);p%expressions(e)%typ=ty_logical
  case(5);p%expressions(e)%real_kind=16
  case(6:8);p%expressions(e)%args(m-5)=e
  case(9);p%expressions(e)%intrinsic_mask=3
  case(10);p%expressions(e)%left=a
  case(11);p%expressions(e)%value%i=1
  case(12);p%expressions(e)%value%r=1
  case(13);p%expressions(e)%value%l=.true.
  case(14);p%expressions(e)%value%s='x'
  case(15);p%expressions(e)%value%real_kind=8
  case(16);p%expressions(e)%character_len=0
  case(17);p%expressions(e)%triplet(2)=.true.
  case(18);p%expressions(e)%args(1)=0
  case(19);p%expressions(e)%args(2)=p%ne+1
  case(20);deallocate(p%expressions(e)%args)
  case(21)
   args=p%expressions(e)%args;deallocate(p%expressions(e)%args)
   allocate(p%expressions(e)%args(0:2));p%expressions(e)%args=args
  case(22);p%expressions(a)%typ=ty_integer
  case(23);p%expressions(a)%real_kind=8
  case(24);p%expressions(p%expressions(e)%args(2))%rank=1
  case(25);p%expressions(p%expressions(e)%args(3))%typ=ty_real
  case(26);p%expressions(e)%constructor_owner=1
  case(27);p%expressions(e)%right3=a
  case(28);p%expressions(e)%real_kind=4
  case(29:31);p%expressions(p%expressions(e)%args(m-28))%left=e
  end select
  call verify_frontend(src,p,d);call expect((d%code==0).eqv.(m==0),'adapter mutation')
  d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
  call expect((d%code==0).eqv.(m==0),'runtime mutation')
 enddo
 enddo
 do mode=1,3
 do m=0,6
  expr='count(a,dim=2,kind=k)'
  if(mode==2)expr='kind('//expr//')'
  if(mode==3)expr='shape('//expr//')'
  src='program p'//nl//'integer,parameter::k=4'//nl//'logical::a(2,3,4)'//nl// &
      'a=.true.'//nl//'print *,'//expr//nl//'end program'
  call parse_subset(src,p,d);call expect(d%code==0,'variable/cache parse')
  e=0;sym=0
  do j=1,p%ne
   if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='count')e=j
  enddo
  a=p%expressions(e)%args(1)
  do j=1,p%ns
   if(p%symbols(j)%name=='k')sym=j
  enddo
  select case(m)
  case(1);p%symbols(p%expressions(a)%symbol)%upper_bound3=5
  case(2);p%expressions(a)%dims(3)=5
  case(3);p%expressions(e)%real_kind=8
  case(4);p%symbols(sym)%constant_value%i=8
  case(5);p%expressions(p%symbols(sym)%initializer_expr)%value%i=8
  case(6);p%symbols(sym)%initializer_expr=p%expressions(e)%args(3)
  end select
  call verify_frontend(src,p,d);call expect((d%code==0).eqv.(m==0),'variable/cache adapter')
  d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
  call expect((d%code==0).eqv.(m==0),'variable/cache runtime')
 enddo
 enddo
 src='program p'//nl//'logical::a(2,3,4)'//nl//'a=.true.'//nl// &
     'print *,count(a,dim=2),count(a,dim=2)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'occurrence parse')
 roots=0;k=0
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='count')then
   k=k+1;roots(k)=j
  endif
 enddo
 call verify_frontend(src,p,d);call expect(d%code==0,'occurrence baseline')
 a=p%expressions(roots(1))%args(2)
 p%expressions(roots(1))%args(2)=p%expressions(roots(2))%args(2)
 p%expressions(roots(2))%args(2)=a
 call verify_frontend(src,p,d);call expect(d%code/=0,'same-value DIM occurrence swap')
 call parse_subset(src,p,d)
 call execute_program(p,d,max_steps=5_int64)
 call expect(d%code/=0,'COUNT shared execution budget')
 src='program p'//nl//'logical::a(2,3,4)'//nl//'a=.true.'//nl// &
     'print *,count(a, &'//nl//' dim=2)'//nl//'print *,count(a, &'//nl//' dim=2)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'continued occurrence parse')
 roots=0;k=0
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='count')then
   k=k+1;roots(k)=j
  endif
 enddo
 call verify_frontend(src,p,d);call expect(d%code==0,'continued occurrence baseline')
 a=p%expressions(roots(1))%args(2)
 p%expressions(roots(1))%args(2)=p%expressions(roots(2))%args(2)
 p%expressions(roots(2))%args(2)=a
 call verify_frontend(src,p,d);call expect(d%code/=0,'swapped continued physical DIM sites')
 src='program p'//nl//'logical::a(2,3,4)'//nl//'a=.true.'//nl// &
     'print *,count( &'//nl//' a &'//nl//' .and. &'//nl//'   a)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'repeated-column continuation parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'distinct continued physical sites')
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='count')e=j
 enddo
 root=p%expressions(e)%args(1);a=p%expressions(root)%left
 p%expressions(root)%left=p%expressions(root)%right;p%expressions(root)%right=a
 call verify_frontend(src,p,d);call expect(d%code/=0,'swapped continued physical MASK sites')
 print *, 'COUNT rank3 native checks:',checks
contains
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
  print *,label,' mode=',mode,' mutation=',m,' dim=',dim
  if(allocated(d%message))print *,d%message
  error stop 1
 endif
 end subroutine
end program
