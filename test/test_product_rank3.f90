! Fresh reconstruction after environment loss; no historical result claimed.
program test_product_rank3
 use iso_fortran_env,only:int64,real64
 use, intrinsic::ieee_arithmetic,only:ieee_value,ieee_positive_inf,ieee_quiet_nan,ieee_is_negative
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:evaluate_constant,evaluate_constant_array,execute_program
 implicit none
 type(program_t)::p,healthy
 type(expr_t),allocatable::grown(:)
 type(expr_t)::saved_product,chain_node
 type(diagnostic_t)::d
 type(value_t)::v
 type(value_t),allocatable::vs(:)
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::src,expr,array,mask,lit,decl
 character(32)::buf
 integer::checks,t,dim,mm,i,j,k,e,a,b,m,mode,root,axes(3),q,want,n,args(3),roots(2),tmp
 logical::selected
 checks=0;mode=0;m=0;dim=0;t=0;mm=0
 do t=1,4
 array='reshape([ &'//nl
 do i=1,24
  write(buf,'(i0)')merge(-1,2,mod(i-1,2)==0)
  lit=trim(buf)
  select case(t)
  case(1);lit=lit//'_4'
  case(2);lit=lit//'_8'
  case(3);lit=lit//'.0_4'
  case(4);lit=lit//'.0_8'
  end select
  if(i>1)array=array//','
 if(i>1.and.mod(i-1,6)==0)array=array//' &'//nl
  array=array//lit
 enddo
 array=array//' &'//nl//'],[2,3,4])'
 do dim=0,3
 do mm=0,3
 expr='product(a'
 if(dim>0)then
  write(buf,'(i0)')dim;expr=expr//',dim='//trim(buf)
 endif
 select case(mm)
 case(1);expr=expr//',mask=.false.'
 case(2);expr=expr//',mask=.true.'
 case(3);expr=expr//',mask=reshape([.true.,.false.],[2,3,4],pad=[.true.,.false.])'
 end select
 expr=expr//')'
 select case(t)
 case(1);decl='integer(4)'
 case(2);decl='integer(8)'
 case(3);decl='real(4)'
 case(4);decl='real(8)'
 end select
 src='program p'//nl//decl//',parameter::a(2,3,4)='//array//nl//'print *,'//expr//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'oracle parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'oracle adapter')
 root=p%code(1)%items(1)
 if(dim==0)then
  call evaluate_constant(p,root,v,d);call expect(d%code==0,'total evaluation')
  want=1
  do k=0,23
   if(mm==1)cycle
   if(mm==3.and.mod(k,2)==1)cycle
   want=want*merge(-1,2,mod(k,2)==0)
  enddo
  call scalar(v,want,t)
 else
  call evaluate_constant_array(p,root,vs,d);call expect(d%code==0,'axis evaluation')
  axes=[2,3,4];n=24/axes(dim)
  call expect(size(vs)==n,'axis size')
  do i=1,n
   want=1
   do k=0,23
    axes=[mod(k,2),mod(k/2,3),k/6]
    select case(dim)
    case(1);q=axes(2)+3*axes(3)
    case(2);q=axes(1)+2*axes(3)
    case(3);q=axes(1)+2*axes(2)
    end select
    if(q/=i-1.or.mm==1)cycle
    if(mm==3.and.mod(k,2)==1)cycle
    want=want*merge(-1,2,mod(k,2)==0)
   enddo
   call scalar(vs(i),want,t)
  enddo
 endif
 enddo
 enddo
 enddo
 ! Every zero extent and every axis retains a typed multiplicative identity.
 do t=1,4
 select case(t)
 case(1);lit='1_4'
 case(2);lit='1_8'
 case(3);lit='1.0_4'
 case(4);lit='1.0_8'
 end select
 do mm=1,3
 axes=[2,3,4];axes(mm)=0
 write(buf,'(i0,a,i0,a,i0)')axes(1),',',axes(2),',',axes(3)
 array='reshape(['//lit//'],['//trim(buf)//'])'
 do dim=0,3
 expr='product('//array
 if(dim>0)then
 write(buf,'(i0)')dim;expr=expr//',dim='//trim(buf)
 endif
 src='program p'//nl//'print *,'//expr//')'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'zero-axis parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'zero-axis adapter')
 root=p%code(1)%items(1)
 if(dim==0)then
 call evaluate_constant(p,root,v,d);call expect(d%code==0,'empty total evaluation')
 call scalar(v,1,t)
 else
 call evaluate_constant_array(p,root,vs,d);call expect(d%code==0,'empty axis evaluation')
 select case(dim)
 case(1);n=axes(2)*axes(3)
 case(2);n=axes(1)*axes(3)
 case(3);n=axes(1)*axes(2)
 end select
 call expect(size(vs)==n,'empty result size')
 do i=1,n
 call scalar(vs(i),1,t)
 enddo
 endif
 enddo
 enddo
 enddo
 ! All three optional-slot graph roots, canonical headers and metadata-only paths.
 do mode=1,5
 do m=0,38
 expr='product(reshape([1],[2,3,4],pad=[2]),dim=2,mask=.true.)'
 if(mode==2)expr='kind('//expr//')'
 if(mode==3)expr='shape('//expr//')'
 if(mode==4)expr='size('//expr//')'
 if(mode==5)expr='shape(product(reshape([1],[0,3,4]),dim=2,mask=.true.))'
 src='program p'//nl//'print *,'//expr//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'mutation parse')
 e=find_product();call expect(e>0,'product root');a=p%expressions(e)%args(1)
 select case(m)
 case(1);p%expressions(e)%rank=1
 case(2);p%expressions(e)%dims(1)=2
 case(3);p%expressions(e)%extent=8
 case(4);p%expressions(e)%typ=ty_logical
 case(5);p%expressions(e)%real_kind=16
 case(6:8);p%expressions(e)%args(m-5)=e
 case(9);p%expressions(e)%intrinsic_mask=1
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
 case(22);p%expressions(a)%typ=ty_logical
 case(23);p%expressions(a)%real_kind=16
 case(24);p%expressions(p%expressions(e)%args(2))%rank=1
 case(25);p%expressions(p%expressions(e)%args(3))%typ=ty_real
 case(26);p%expressions(e)%constructor_owner=1
 case(27);p%expressions(e)%right3=a
 case(28);p%expressions(e)%real_kind=8
 case(29:31);p%expressions(p%expressions(e)%args(m-28))%left=e
 case(32);p%expressions(p%expressions(e)%args(3))%real_kind=8
 case(33);p%expressions(e)%value%tag=ty_integer
 case(34);p%expressions(e)%bound_type=1
 case(35);p%expressions(e)%length_expr=a
 case(36);p%expressions(e)%third=a
 case(37);p%expressions(a)%value%i=1
 case(38);p%expressions(e)%generic_id=1
 end select
 call verify_frontend(src,p,d);call expect((d%code==0).eqv.(m==0),'mutation adapter')
 d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
 call expect((d%code==0).eqv.(m==0),'mutation runtime')
 enddo
 enddo
 ! Declared shape/cache inconsistencies cannot hide behind metadata-only contexts.
 do mode=1,4
 do m=0,8
 expr='product(a,dim=2,mask=mask)'
 if(mode==2)expr='kind('//expr//')'
 if(mode==3)expr='shape('//expr//')'
 if(mode==4)expr='size('//expr//')'
 src='program p'//nl//'integer::a(2,3,4)'//nl//'logical::mask(2,3,4)'//nl// &
 'a=1'//nl//'mask=.true.'//nl//'print *,'//expr//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'variable mutation parse')
 e=find_product();a=p%expressions(e)%args(1);b=p%expressions(e)%args(3)
 select case(m)
 case(1);p%symbols(p%expressions(a)%symbol)%upper_bound3=5
 case(2);p%expressions(a)%dims(3)=5
 case(3);p%symbols(p%expressions(b)%symbol)%upper_bound2=4
 case(4);p%expressions(b)%dims(2)=4
 case(5);p%expressions(b)%rank=2
 case(6);p%symbols(p%expressions(a)%symbol)%real_kind=8
 case(7);p%expressions(a)%value%i=1
 case(8);p%expressions(b)%value%l=.true.
 end select
 call verify_frontend(src,p,d);call expect((d%code==0).eqv.(m==0),'variable mutation adapter')
 d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
 call expect((d%code==0).eqv.(m==0),'variable mutation runtime')
 enddo
 enddo
 ! Metadata must not read undefined ARRAY contents; kinds and zero identity survive empty axes.
 do t=1,4
 select case(t)
 case(1);decl='integer(4)'
 case(2);decl='integer(8)'
 case(3);decl='real(4)'
 case(4);decl='real(8)'
 end select
 do dim=1,3
 write(buf,'(i0)')dim
 src='program p'//nl//decl//'::a(2,3,4)'//nl// &
 'print *,kind(product(a)),shape(product(a,dim='//trim(buf)//')),size(product(a,dim='//trim(buf)//'))'//nl//'end program'
 call run_ok(src,'undefined metadata')
 src='program p'//nl//decl//'::a(2,3,4)'//nl// &
 'print *,product(a,mask=.false.),product(a,dim='//trim(buf)//',mask=.false.)'//nl//'end program'
 call run_ok(src,'false-mask undefined')
 enddo
 src='program p'//nl//decl//'::a(2,0,4)'//nl//'print *,product(a,dim=2),product(a)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'empty parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'empty adapter')
 d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64);call expect(d%code==0,'empty variable runtime')
 enddo
 src='program p'//nl//'integer::a(2,3,4)'//nl//'a=1'//nl// &
 'print *,product(a,dim=2),count(a>0,dim=2),product(a,dim=2)'//nl//'end program'
 call run_ok(src,'mixed COUNT PRODUCT owner restore');healthy=p
 roots=0;k=0
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='product')then
   k=k+1;roots(k)=j
  endif
 enddo
 tmp=p%expressions(roots(1))%args(2)
 p%expressions(roots(1))%args(2)=p%expressions(roots(2))%args(2)
 p%expressions(roots(2))%args(2)=tmp
 call verify_frontend(src,p,d);call expect(d%code/=0,'same-value DIM swap')
 p=healthy;d=diagnostic_t();call execute_program(p,d,max_steps=1_int64)
 call expect(d%code/=0,'shared budget')
 d=diagnostic_t();call execute_program(healthy,d,max_steps=100000_int64)
 call expect(d%code==0,'healthy retry after error')
 src='program p'//nl//'integer::a(2,3,4)'//nl//'a=1'//nl// &
 'print *,product(reshape([count(a>0)],[2,3,4],pad=[1])),count(reshape([product(a)],[2,3,4],pad=[1])>0)'//nl//'end program'
 call run_ok(src,'nested PRODUCT COUNT ownership')
 src='program p'//nl//'integer::a(2,3,4)'//nl//'a=1'//nl// &
 'print *,product(a, &'//nl//' dim=2)'//nl//'print *,product(a, &'//nl//' dim=2)'//nl//'end program'
 call run_ok(src,'continued PRODUCT ownership')
 roots=0;k=0
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='product')then
   k=k+1;roots(k)=j
  endif
 enddo
 tmp=p%expressions(roots(1))%args(2)
 p%expressions(roots(1))%args(2)=p%expressions(roots(2))%args(2)
 p%expressions(roots(2))%args(2)=tmp
 call verify_frontend(src,p,d);call expect(d%code/=0,'continued same-value DIM swap')
 src='program p'//nl//'integer::a(2048,0,2048)'//nl//'print *,product(a,dim=2)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'result-cap parse')
 call execute_program(p,d,max_steps=100000_int64);call expect(d%code/=0,'empty input large result cap')
 d=diagnostic_t();call execute_program(healthy,d,max_steps=100000_int64);call expect(d%code==0,'retry after cap')
 ! Bounded structural proof: shared DAG work is charged by expanded visits.
 do mode=1,2
 do m=0,1
 src='program p'//nl//'integer::a(1,1,1)'//nl//'a=1'//nl//'print *,product(a)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'budget graph parse')
 e=find_product();a=p%expressions(e)%args(1);saved_product=p%expressions(e)
 if(mode==1)then
 n=merge(8,16,m==0)
 else
 n=merge(255,256,m==0)
 endif
 allocate(grown(p%ne+n+1));grown(:p%ne)=p%expressions(:p%ne)
 b=a
 do j=1,n
 chain_node=expr_t();chain_node%kind=ex_unary;chain_node%op='+'
 chain_node%typ=ty_integer;chain_node%real_kind=4;chain_node%rank=3
 chain_node%dims=1;chain_node%extent=-1;chain_node%left=b
 if(mode==1)then
 chain_node%kind=ex_binary;chain_node%right=b
 endif
 grown(p%ne+j)=chain_node;b=p%ne+j
 enddo
 grown(p%ne+n+1)=saved_product;grown(p%ne+n+1)%args(1)=b
 p%ne=p%ne+n+1;call move_alloc(grown,p%expressions)
 call expect(valid_product_rank3_header(p,p%ne).eqv.(m==0),'expanded DAG/depth boundary')
 if(m==1)then
 p%code(p%nc)%items(1)=p%ne
 d=diagnostic_t();call execute_program(p,d,max_steps=1000000_int64)
 call expect(d%code/=0,'runtime bounded graph rejection')
 endif
 enddo
 enddo
 d=diagnostic_t();call execute_program(healthy,d,max_steps=100000_int64)
 call expect(d%code==0,'healthy retry after graph budget')
 ! Legal repeated continuation sites bind structurally; forged physical IDs fail closed.
 src='program p'//nl//'integer::a(2,3,4)'//nl//'a=1'//nl// &
 'print *,product( &'//nl//' a &'//nl//' + &'//nl//' a)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'ambiguous occurrence parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'same-category continuation structurally accepted')
 call check_continued_occurrences('product')
 src='program p'//nl//'integer::a(2,3,4)'//nl//'a=1'//nl// &
 'print *,product(a),sum(a),count(a>0),any(a>0),any(reshape([product(a)],[2,3,4],pad=[1])>0)'//nl//'end program'
 call run_ok(src,'PRODUCT SUM COUNT ANY nested owners')
 ! Selected invalid REAL4 values cannot be hidden by an earlier zero.
 do mode=0,3
 do m=1,3
 expr='product(reshape([0.0_4,1.0_4],[2,1,1])'
 if(mode>0)then
 write(buf,'(i0)')mode;expr=expr//',dim='//trim(buf)
 endif
 src='program p'//nl//'print *,'//expr//')'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'selected invalid parse')
 e=0
 do j=1,p%ne
 if(p%expressions(j)%kind/=ex_literal.or.p%expressions(j)%typ/=ty_real)cycle
 if(p%expressions(j)%value%r==1.0_real64)e=j
 enddo
 call expect(e>0,'selected invalid literal found')
 select case(m)
 case(1);p%expressions(e)%value%r=ieee_value(0.0_real64,ieee_positive_inf)
 case(2);p%expressions(e)%value%r=ieee_value(0.0_real64,ieee_quiet_nan)
 case(3);p%expressions(e)%value%r=1.0e40_real64
 end select
 call execute_program(p,d,max_steps=100000_int64);call expect(d%code/=0,'selected invalid after zero rejected')
 enddo
 enddo
 src='program p'//nl//'print *,product(reshape([0.0_8,-1.0_8],[2,1,1]))'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'signed zero parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'signed zero source')
 call evaluate_constant(p,p%code(1)%items(1),v,d);call expect(d%code==0,'signed zero evaluate')
 call expect(v%tag==ty_real.and.v%real_kind==8.and.v%r==0,'signed zero typed')
 call expect(ieee_is_negative(v%r),'later negative preserves negative zero')
 src='program p'//nl//'print *,product(reshape([1.0e-30_4,1.0e-30_4,1.0e30_4],[3,1,1]))'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'underflow parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'underflow source')
 call evaluate_constant(p,p%code(1)%items(1),v,d);call expect(d%code==0,'underflow evaluate')
 call expect(v%r==0.and.v%real_kind==4,'target-kind sequential underflow')
 d=diagnostic_t();call execute_program(healthy,d,max_steps=100000_int64);call expect(d%code==0,'healthy retry after nonfinite')
 ! Standard positional MASK overload has a LOGICAL second actual, not DIM.
 src='program p'//nl//'integer::a(2,3,4)'//nl//'a=2'//nl// &
 'print *,product(a,.true.),product(a,.false.),product(a,a>1)'//nl//'end program'
 call run_ok(src,'positional MASK overloads')
 src='program p'//nl//'integer::a(2,3,4)'//nl//'a=2'//nl// &
 'print *,product(a,.true.),product(a,.true.)'//nl//'end program'
 call run_ok(src,'positional MASK occurrence baseline')
 roots=0;k=0
 do j=1,p%ne
 if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='product')then
 k=k+1;roots(k)=j
 endif
 enddo
 call expect(k==2,'positional MASK roots')
 tmp=p%expressions(roots(1))%args(2)
 p%expressions(roots(1))%args(2)=p%expressions(roots(2))%args(2)
 p%expressions(roots(2))%args(2)=tmp
 call verify_frontend(src,p,d);call expect(d%code/=0,'same-valued positional MASK source swap')
 print *,'PRODUCT rank3 fresh native checks:',checks
contains
 subroutine check_continued_occurrences(name)
 character(*),intent(in)::name
 integer::q,tree,l,r,ll,rr
 tree=0
 do q=1,p%ne
  if(p%expressions(q)%kind/=ex_call.or.p%expressions(q)%op/=name)cycle
  tree=p%expressions(q)%args(1)
 enddo
 call expect(tree>0,'continued reduction tree found')
 call expect(p%expressions(tree)%kind==ex_binary,'continued binary tree found')
 l=p%expressions(tree)%left;r=p%expressions(tree)%right
 ll=p%expressions(l)%line;rr=p%expressions(r)%line
 call expect(ll/=rr.and.p%expressions(l)%column==p%expressions(r)%column, &
  'distinct physical same-column source occurrences')
 p%expressions(l)%line=rr;p%expressions(r)%line=ll
 d=diagnostic_t();call verify_frontend(src,p,d)
 call expect(d%code/=0,'continued physical occurrence swap rejected')
 p%expressions(l)%line=ll;p%expressions(r)%line=ll
 d=diagnostic_t();call verify_frontend(src,p,d)
 call expect(d%code/=0,'continued physical occurrence copy rejected')
 p%expressions(r)%line=rr
 d=diagnostic_t();call verify_frontend(src,p,d)
 call expect(d%code==0,'restored continued source accepted')
 end subroutine
 integer function find_product()result(x)
 integer::j
 x=0
 do j=1,p%ne
 if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='product')x=j
 enddo
 end function
 subroutine scalar(v,w,t)
 type(value_t),intent(in)::v
 integer,intent(in)::w,t
 call expect(v%real_kind==merge(4,8,mod(t,2)==1),'result kind')
 if(t<=2)then
 call expect(v%tag==ty_integer.and.v%i==w,'integer oracle')
 else
 call expect(v%tag==ty_real.and.v%r==real(w,real64),'real exact oracle')
 endif
 end subroutine
 subroutine run_ok(s,label)
 character(*),intent(in)::s,label
 call parse_subset(s,p,d);call expect(d%code==0,label//' parse')
 call verify_frontend(s,p,d);call expect(d%code==0,label//' adapter')
 call execute_program(p,d,max_steps=100000_int64);call expect(d%code==0,label//' runtime')
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
 print *,label,' mode=',mode,' mutation=',m,' dim=',dim,' type=',t,' mask=',mm
 if(allocated(d%message))print *,d%message
 error stop 1
 endif
 end subroutine
end program
