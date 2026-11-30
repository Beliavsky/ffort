! SPDX-License-Identifier: MIT
program test_maxmin_rank3
 use, intrinsic::iso_fortran_env,only:int64,real32,real64
 use, intrinsic::ieee_arithmetic,only:ieee_value,ieee_positive_inf,ieee_quiet_nan
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:evaluate_constant,evaluate_constant_array,evaluate_constant_shape,execute_program
 implicit none
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::d
 type(value_t)::v,want
 type(value_t),allocatable::vs(:)
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::src,op,decl,array,lit,expr,mask,low
 character(48)::buf
 integer::checks=0,o,t,dim,mm,i,k,n,q,root,e,a,m,mode,axis,coords(3),axes(3),result_axes(3),j
 integer(int64)::result_dims(3)
 logical::selected
 do o=1,2
 op='maxval';if(o==2)op='minval'
 do t=1,4
 call set_decl()
 array='reshape([ &'//nl;mask='reshape([ &'//nl
 do i=1,24
  write(buf,'(i0)')mod(i*7,29)-14;lit=trim(buf)
  select case(t)
  case(1);lit=lit//'_4'
  case(2);lit=lit//'_8'
  case(3);lit=lit//'.0_4'
  case(4);lit=lit//'.0_8'
  end select
  if(i>1)then
   array=array//',';mask=mask//','
   if(mod(i-1,6)==0)then
    array=array//' &'//nl;mask=mask//' &'//nl
   endif
  endif
  array=array//lit
  if(mod(i-1,3)/=1)then
   mask=mask//'.true.'
  else
   mask=mask//'.false.'
  endif
 enddo
 array=array//' &'//nl//'],[2,3,4])';mask=mask//' &'//nl//'],[2,3,4])'
 do dim=0,3
 do mm=0,3
 expr=op//'(a'
 if(dim>0)then
  write(buf,'(i0)')dim;expr=expr//',dim='//trim(buf)
 endif
 select case(mm)
 case(1);expr=expr//',mask=.false.'
 case(2);expr=expr//',mask=.true.'
 case(3);expr=expr//',mask='//mask
 end select
 src='program p'//nl//decl//',parameter::a(2,3,4)='//array//nl// &
  'print *,'//expr//')'//nl//'end program'
 call compile(src)
 root=p%code(1)%items(1);axes=[2,3,4]
 if(dim==0)then
  d=diagnostic_t();call evaluate_constant(p,root,v,d)
  call expect(d%code==0,'numeric total evaluates')
  want=identity()
  do k=0,23
   if(mm==1.or.(mm==3.and.mod(k,3)==1))cycle
   call include_value(mod((k+1)*7,29)-14)
  enddo
  call same(v,want)
 else
  d=diagnostic_t();call evaluate_constant_shape(p,root,result_dims,d)
  call expect(d%code==0,'DIM result shape evaluates')
  result_axes=1;j=0
  do i=1,3
   if(i==dim)cycle
   j=j+1;result_axes(j)=axes(i)
  enddo
  call expect(all(result_dims==int(result_axes,int64)),'DIM retains unreduced axes in order')
  d=diagnostic_t();call evaluate_constant_array(p,root,vs,d)
  call expect(d%code==0,'DIM result values evaluate')
  n=24/axes(dim);call expect(size(vs)==n,'DIM result element count')
  do i=1,n
   want=identity()
   do k=0,23
    coords=[mod(k,2),mod(k/2,3),k/6]
    select case(dim)
    case(1);q=coords(2)+3*coords(3)
    case(2);q=coords(1)+2*coords(3)
    case(3);q=coords(1)+2*coords(2)
    end select
    if(q/=i-1.or.mm==1.or.(mm==3.and.mod(k,3)==1))cycle
    call include_value(mod((k+1)*7,29)-14)
   enddo
   call same(vs(i),want)
  enddo
 endif
 enddo
 enddo
 ! Empty reduced dimensions yield identity; empty retained dimensions no values.
 do axis=1,3
 axes=[2,3,4];axes(axis)=0
 write(buf,'(i0,a,i0,a,i0)')axes(1),',',axes(2),',',axes(3)
 select case(t)
 case(1);lit='1_4'
 case(2);lit='1_8'
 case(3);lit='1.0_4'
 case(4);lit='1.0_8'
 end select
 array='reshape(['//lit//'],['//trim(buf)//'])'
 do dim=0,3
 expr=op//'('//array
 if(dim>0)then
  write(buf,'(i0)')dim;expr=expr//',dim='//trim(buf)
 endif
 src='program p'//nl//'print *,'//expr//',mask=.false.)'//nl//'end program'
 call compile(src);root=p%code(1)%items(1);want=identity()
 if(dim==0)then
  d=diagnostic_t();call evaluate_constant(p,root,v,d)
  call expect(d%code==0,'empty total');call same(v,want)
 else
  d=diagnostic_t();call evaluate_constant_array(p,root,vs,d)
  call expect(d%code==0,'empty DIM')
  n=1
  do i=1,3
   if(i/=dim)n=n*axes(i)
  enddo
  call expect(size(vs)==n,'empty DIM shape')
  do i=1,n
   call same(vs(i),want)
  enddo
 endif
 enddo
 enddo
 enddo
 enddo
 ! Actual minimum representable values must not be replaced by -HUGE.
 do o=1,2
 op='maxval';if(o==2)op='minval'
 do t=1,2
 call set_decl()
 low='-huge(0_4)-1_4';if(t==2)low='-huge(0_8)-1_8'
 do mm=1,3
 mask='[.true.,.false.,.false.]'
 if(mm==2)mask='[.false.,.false.,.true.]'
 if(mm==3)mask='[.true.,.false.,.true.]'
 src='program p'//nl//decl//',parameter::lo='//low//nl// &
  decl//',parameter::a(3,1,1)=reshape([lo,0,lo],[3,1,1])'//nl// &
  'print *,'//op//'(a,mask=reshape('//mask//',[3,1,1]))'//nl//'end program'
 if(t==2)src='program p'//nl//decl//',parameter::lo='//low//nl// &
  decl//',parameter::a(3,1,1)=reshape([lo,0_8,lo],[3,1,1])'//nl// &
  'print *,'//op//'(a,mask=reshape('//mask//',[3,1,1]))'//nl//'end program'
 call compile(src);root=p%code(1)%items(1)
 d=diagnostic_t();call evaluate_constant(p,root,v,d)
 call expect(d%code==0,'selected minimum evaluates')
 call expect(v%i==-int(huge(0),int64)-1_int64.or.t==2,'selected INTEGER4 minimum')
 if(t==2)call expect(v%i==-huge(0_int64)-1_int64,'selected INTEGER8 minimum')
 enddo
 enddo
 enddo
 ! Independent malformed-header rejection including metadata-only contexts.
 do o=1,2
 op='maxval';if(o==2)op='minval'
 do mode=1,4
 expr=op//'(reshape([1],[2,3,4],pad=[2]),dim=2,mask=.true.)'
 if(mode==2)expr='kind('//expr//')'
 if(mode==3)expr='shape('//expr//')'
 if(mode==4)expr='size('//expr//')'
 src='program p'//nl//'print *,'//expr//nl//'end program'
 call compile(src);healthy=p;e=0
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op==op)e=j
 enddo
 call expect(e>0,'extrema root found')
 do m=1,3
  bad=p
  select case(m)
  case(1)
   deallocate(bad%expressions)
   allocate(bad%expressions(0:size(p%expressions)-1))
   bad%expressions(:)=p%expressions
  case(2)
   deallocate(bad%symbols)
   allocate(bad%symbols(0:size(p%symbols)-1))
   bad%symbols(:)=p%symbols
  case(3)
   deallocate(bad%expressions(e)%args)
   allocate(bad%expressions(e)%args(0:size(p%expressions(e)%args)-1))
   bad%expressions(e)%args(:)=p%expressions(e)%args
  end select
  call expect(.not.valid_maxmin_rank3_header(bad,e),'public extrema header rejects shifted storage bounds')
 enddo
 do m=1,12
  bad=p;a=p%expressions(e)%args(1)
  select case(m)
  case(1);bad%expressions(e)%rank=1
  case(2);bad%expressions(e)%dims(1)=2
  case(3);bad%expressions(e)%extent=8
  case(4);bad%expressions(e)%real_kind=16
  case(5);bad%expressions(e)%args(1)=e
  case(6);bad%expressions(e)%args(2)=p%ne+1
  case(7);bad%expressions(e)%args(3)=0
  case(8);bad%expressions(e)%value%i=1
  case(9);bad%expressions(e)%intrinsic_mask=1
  case(10);bad%expressions(a)%rank=4
  case(11);bad%expressions(p%expressions(e)%args(3))%real_kind=8
  case(12);bad%expressions(e)%left=a
  end select
  call expect(.not.valid_maxmin_rank3_header(bad,e),'public extrema header rejects mutation')
  d=diagnostic_t();call execute_program(bad,d,max_steps=100000_int64)
  call expect(d%code/=0,'runtime rejects malformed extrema even under inquiry')
 enddo
 enddo
 enddo
 ! Selected cached nonfinite or out-of-kind REAL values cannot hide behind MAX/MIN.
 do o=1,2
 op='maxval';if(o==2)op='minval'
 do t=3,4
 call set_decl()
 array='reshape([0.0_4,1.0_4],[2,1,1])'
 if(t==4)array='reshape([0.0_8,1.0_8],[2,1,1])'
 src='program p'//nl//decl//',parameter::a(2,1,1)='//array//nl// &
  'print *,'//op//'(a)'//nl//'end program'
 call compile(src);root=p%code(1)%items(1);a=p%expressions(p%expressions(root)%args(1))%symbol
 do m=1,3
  bad=p
  select case(m)
  case(1);bad%symbols(a)%constant_values(2)%r=ieee_value(0.0_real64,ieee_positive_inf)
  case(2);bad%symbols(a)%constant_values(2)%r=ieee_value(0.0_real64,ieee_quiet_nan)
  case(3)
   bad%symbols(a)%constant_values(2)%r=1.0e40_real64
   if(t==4)bad%symbols(a)%constant_values(2)%real_kind=4
  end select
  d=diagnostic_t();call evaluate_constant(bad,root,v,d)
  call expect(d%code/=0,'selected invalid REAL cached element rejects')
 enddo
 enddo
 enddo
 d=diagnostic_t();call execute_program(healthy,d,max_steps=100000_int64)
 call expect(d%code==0,'healthy retry after malformed/nonfinite metadata')
 src='program p'//nl//'print *,maxval([1,2]),minval(reshape([1,2],[1,2]),dim=1)'//nl//'end program'
 call compile(src);d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
 call expect(d%code==0,'lower rank baseline preserved')
 print *,'MAXVAL/MINVAL rank3 native checks:',checks
contains
 subroutine set_decl()
  select case(t)
  case(1);decl='integer(4)'
  case(2);decl='integer(8)'
  case(3);decl='real(4)'
  case(4);decl='real(8)'
  end select
 end subroutine
 function identity()result(x)
  type(value_t)::x
  x=value_t(real_kind=merge(4,8,mod(t,2)==1))
  if(t<=2)then
   x%tag=ty_integer;x%i=int(huge(0),int64)
   if(t==2)x%i=huge(0_int64)
   if(o==1)x%i=-x%i-1_int64
  else
   x%tag=ty_real;x%r=huge(0.0_real64)
   if(t==3)x%r=real(huge(0.0_real32),real64)
   if(o==1)x%r=-x%r
  endif
 end function
 subroutine include_value(number)
  integer,intent(in)::number
  if(t<=2)then
   if(o==1)want%i=max(want%i,int(number,int64))
   if(o==2)want%i=min(want%i,int(number,int64))
  else
   if(o==1)want%r=max(want%r,real(number,real64))
   if(o==2)want%r=min(want%r,real(number,real64))
  endif
 end subroutine
 subroutine same(x,y)
  type(value_t),intent(in)::x,y
  call expect(x%tag==y%tag.and.x%real_kind==y%real_kind,'result type/kind')
  if(y%tag==ty_integer)then
   call expect(x%i==y%i,'independent integer oracle')
  else
   call expect(x%r==y%r,'independent finite real oracle')
  endif
 end subroutine
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d);call expect(d%code==0,'parse extrema fixture')
  d=diagnostic_t();call verify_frontend(text,p,d);call expect(d%code==0,'verify extrema fixture')
 end subroutine
 subroutine expect(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *,label,' operation=',o,' type=',t,' dim=',dim,' mask=',mm,' mutation=',m,' mode=',mode
  if(allocated(d%message))print *,d%message
  error stop 1
 end subroutine
end program
