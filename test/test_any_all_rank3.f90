program test_any_all_rank3
 use iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:evaluate_constant,evaluate_constant_array,execute_program
 implicit none
 type(program_t)::p,healthy
 type(diagnostic_t)::d
 type(value_t)::v
 type(value_t),allocatable::vs(:)
 type(expr_t),allocatable::grown(:)
 type(expr_t)::saved,chain
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::src,expr,op,shape,dimtext
 character(32)::buf
 integer::checks,which,dim,empty,i,j,k,q,n,e,a,m,mode,xyz(3),sh(3),roots(2),tmp,args(2),old
 logical::want,cell
 checks=0;mode=0;m=0
 do which=1,2
 op='any';if(which==2)op='all'
 do empty=0,3
 sh=[2,3,4];if(empty>0)sh(empty)=0
 write(buf,'(i0,a,i0,a,i0)')sh(1),',',sh(2),',',sh(3);shape=trim(buf)
 do dim=0,3
 expr=op//'(a'
 if(dim>0)then
 write(buf,'(i0)')dim;expr=expr//',dim='//trim(buf)//'_8'
 endif
 expr=expr//')'
 src='program p'//nl//'logical,parameter::a('//shape//')=reshape([.true.,.false.,.true.],['//shape//'],pad=[.false.,.true.])'//nl// &
 'print *,'//expr//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'oracle parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'oracle adapter')
 e=p%code(1)%items(1)
 if(dim==0)then
 call evaluate_constant(p,e,v,d);call expect(d%code==0,'total evaluate')
 want=which==2
 do k=0,product(sh)-1
 cell=(k==0.or.k==2.or.(k>=3.and.mod(k-3,2)==1))
 if(which==1)want=want.or.cell
 if(which==2)want=want.and.cell
 enddo
 call logical_value(v,want)
 else
 call evaluate_constant_array(p,e,vs,d);call expect(d%code==0,'axis evaluate')
 select case(dim)
 case(1);n=sh(2)*sh(3)
 case(2);n=sh(1)*sh(3)
 case(3);n=sh(1)*sh(2)
 end select
 call expect(size(vs)==n,'axis result size')
 do i=1,n
 want=which==2
 do k=0,product(sh)-1
 xyz=[mod(k,sh(1)),mod(k/sh(1),sh(2)),k/(sh(1)*sh(2))]
 select case(dim)
 case(1);q=xyz(2)+sh(2)*xyz(3)
 case(2);q=xyz(1)+sh(1)*xyz(3)
 case(3);q=xyz(1)+sh(1)*xyz(2)
 end select
 if(q/=i-1)cycle
 cell=(k==0.or.k==2.or.(k>=3.and.mod(k-3,2)==1))
 if(which==1)want=want.or.cell
 if(which==2)want=want.and.cell
 enddo
 call logical_value(vs(i),want)
 enddo
 endif
 enddo
 enddo
 enddo
 do which=1,2
 op='any';if(which==2)op='all'
 do mode=1,4
 do m=0,31
 expr=op//'(reshape([.true.],[2,3,4],pad=[.false.]),dim=2)'
 if(mode==2)expr='kind('//expr//')'
 if(mode==3)expr='shape('//expr//')'
 if(mode==4)expr='shape('//op//'(reshape([.true.],[0,3,4]),dim=2))'
 src='program p'//nl//'print *,'//expr//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'mutation parse');e=find_root();a=p%expressions(e)%args(1)
 select case(m)
 case(1);p%expressions(e)%rank=1
 case(2);p%expressions(e)%dims(1)=2
 case(3);p%expressions(e)%extent=8
 case(4);p%expressions(e)%typ=ty_integer
 case(5);p%expressions(e)%real_kind=8
 case(6:7);p%expressions(e)%args(m-5)=e
 case(8);p%expressions(e)%intrinsic_mask=1
 case(9);p%expressions(e)%left=a
 case(10);p%expressions(e)%value%i=1
 case(11);p%expressions(e)%value%r=1
 case(12);p%expressions(e)%value%l=.true.
 case(13);p%expressions(e)%value%s='x'
 case(14);p%expressions(e)%value%real_kind=8
 case(15);p%expressions(e)%character_len=0
 case(16);p%expressions(e)%triplet(2)=.true.
 case(17);p%expressions(e)%args(1)=0
 case(18);p%expressions(e)%args(2)=p%ne+1
 case(19);deallocate(p%expressions(e)%args)
 case(20)
 args=p%expressions(e)%args;deallocate(p%expressions(e)%args)
 allocate(p%expressions(e)%args(0:1));p%expressions(e)%args=args
 case(21);p%expressions(a)%typ=ty_integer
 case(22);p%expressions(a)%real_kind=8
 case(23);p%expressions(p%expressions(e)%args(2))%rank=1
 case(24);p%expressions(p%expressions(e)%args(2))%typ=ty_real
 case(25);p%expressions(e)%constructor_owner=1
 case(26);p%expressions(e)%right3=a
 case(27:28);p%expressions(p%expressions(e)%args(m-26))%left=e
 case(29);p%expressions(e)%value%tag=ty_logical
 case(30);p%expressions(e)%generic_id=1
 case(31);p%expressions(a)%value%i=1
 end select
 call verify_frontend(src,p,d);call expect((d%code==0).eqv.(m==0),'mutation adapter')
 d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
 call expect((d%code==0).eqv.(m==0),'mutation runtime')
 enddo
 enddo
 do m=0,5
 src='program p'//nl//'logical::a(2,3,4)'//nl//'a=.true.'//nl//'print *,'//op//'(a)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'total header parse');e=find_root()
 select case(m)
 case(1);p%expressions(e)%intrinsic_mask=3
 case(2);p%expressions(e)%rank=2
 case(3);p%expressions(e)%extent=-1
 case(4);p%expressions(e)%dims(1)=1
 case(5);p%expressions(e)%args(1)=e
 end select
 call verify_frontend(src,p,d);call expect((d%code==0).eqv.(m==0),'total header adapter')
 call execute_program(p,d,max_steps=100000_int64);call expect((d%code==0).eqv.(m==0),'total header runtime')
 enddo
 do mode=1,3
 do m=0,5
 expr=op//'(a,dim=2)';if(mode==2)expr='kind('//expr//')'
 if(mode==3)expr='shape('//expr//')'
 src='program p'//nl//'logical::a(2,3,4)'//nl//'a=.true.'//nl//'print *,'//expr//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'descriptor parse');e=find_root();a=p%expressions(e)%args(1)
 select case(m)
 case(1);p%symbols(p%expressions(a)%symbol)%upper_bound3=5
 case(2);p%expressions(a)%dims(3)=5
 case(3);p%symbols(p%expressions(a)%symbol)%real_kind=8
 case(4);p%expressions(a)%value%l=.true.
 case(5);p%expressions(a)%rank=2
 end select
 call verify_frontend(src,p,d);call expect((d%code==0).eqv.(m==0),'descriptor adapter')
 call execute_program(p,d,max_steps=100000_int64);call expect((d%code==0).eqv.(m==0),'descriptor runtime')
 enddo
 enddo
 src='program p'//nl//'logical::a(2,3,4)'//nl//'print *,kind('//op//'(a)),shape('//op//'(a,dim=2))'//nl//'end program'
 call run_ok(src,'undefined metadata')
 src='program p'//nl//'logical::a(2,3,4)'//nl//'a(1,1,1)=.true.'//nl//'print *,'//op//'(a)'//nl//'end program'
 if(which==2)src='program p'//nl//'logical::a(2,3,4)'//nl//'a(1,1,1)=.false.'//nl//'print *,all(a)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'undefined tail parse')
 call execute_program(p,d,max_steps=100000_int64);call expect(d%code/=0,'required tail not shortcircuited')
 call expect(index(d%message,'uninitialized')>0,'undefined tail diagnostic')
 do dim=1,3
 write(buf,'(i0)')dim
 src='program p'//nl//'logical::a(2,3,4)'//nl//'a(1,1,1)=.true.'//nl//'print *,any(a,dim='//trim(buf)//')'//nl//'end program'
 if(which==2)src='program p'//nl//'logical::a(2,3,4)'//nl//'a(1,1,1)=.false.'//nl//'print *,all(a,dim='//trim(buf)//')'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'axis undefined parse')
 call execute_program(p,d,max_steps=100000_int64);call expect(d%code/=0,'axis required tail')
 call expect(index(d%message,'uninitialized')>0,'axis undefined diagnostic')
 enddo

 src='program p'//nl//'logical::a(2,3,4)'//nl//'a=.true.'//nl//'print *,'//op//'(a,dim=2),'//op//'(a,dim=2)'//nl//'end program'
 call run_ok(src,'occurrence baseline');healthy=p
 roots=0;k=0
 do j=1,p%ne
 if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op==op)then
 k=k+1;roots(k)=j
 endif
 enddo
 tmp=p%expressions(roots(1))%args(2);p%expressions(roots(1))%args(2)=p%expressions(roots(2))%args(2)
 p%expressions(roots(2))%args(2)=tmp
 call verify_frontend(src,p,d);call expect(d%code/=0,'same-valued DIM swap')
 src='program p'//nl//'logical::a(2,3,4)'//nl//'a=.true.'//nl// &
 'print *,'//op//'(a, &'//nl//' dim=2)'//nl//'print *,'//op//'(a, &'//nl//' dim=2)'//nl//'end program'
 call run_ok(src,'continued occurrence baseline')
 roots=0;k=0
 do j=1,p%ne
 if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op==op)then
 k=k+1;roots(k)=j
 endif
 enddo
 tmp=p%expressions(roots(1))%args(2);p%expressions(roots(1))%args(2)=p%expressions(roots(2))%args(2)
 p%expressions(roots(2))%args(2)=tmp
 call verify_frontend(src,p,d);call expect(d%code/=0,'continued physical DIM swap')
 src='program p'//nl//'logical::a(2,3,4)'//nl//'a=.true.'//nl// &
 'print *,'//op//'( &'//nl//' a &'//nl//' .or. &'//nl//' a)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'ambiguity parse')
 call verify_frontend(src,p,d);call expect(d%code==0,'same-category continuation structurally accepted')
 call check_continued_occurrences(op)
 do mode=1,2
 do m=0,1
 src='program p'//nl//'logical::a(1,1,1)'//nl//'a=.true.'//nl//'print *,'//op//'(a)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'budget parse');e=find_root();a=p%expressions(e)%args(1);saved=p%expressions(e)
 if(mode==1)then
 n=merge(8,16,m==0)
 else
 n=merge(255,256,m==0)
 endif
 allocate(grown(p%ne+n+1));grown(:p%ne)=p%expressions(:p%ne);old=a
 do j=1,n
 chain=expr_t();chain%kind=ex_unary;chain%op='.not.';chain%typ=ty_logical
 chain%real_kind=4;chain%rank=3;chain%dims=1;chain%extent=-1;chain%left=old
 if(mode==1)then
 chain%kind=ex_binary;chain%op='.or.';chain%right=old
 endif
 grown(p%ne+j)=chain;old=p%ne+j
 enddo
 grown(p%ne+n+1)=saved;grown(p%ne+n+1)%args(1)=old
 p%ne=p%ne+n+1;call move_alloc(grown,p%expressions)
 call expect(valid_any_all_rank3_header(p,p%ne).eqv.(m==0),'expanded DAG/depth guard')
 if(m==1)then
 p%code(p%nc)%items(1)=p%ne;d=diagnostic_t();call execute_program(p,d,max_steps=1000000_int64)
 call expect(d%code/=0,'runtime graph limit')
 endif
 enddo
 enddo
 src='program p'//nl//'logical::a(2048,0,2048)'//nl//'print *,'//op//'(a,dim=2)'//nl//'end program'
 call parse_subset(src,p,d);call expect(d%code==0,'cap parse');call execute_program(p,d,max_steps=100000_int64)
 call expect(d%code/=0,'result cap')
 d=diagnostic_t();call execute_program(healthy,d,max_steps=100000_int64);call expect(d%code==0,'healthy retry')
 enddo
 src='program p'//nl//'integer::a(2,3,4)'//nl//'a=1'//nl// &
 'print *,any(a>0),all(a>0),sum(a),count(a>0),any(reshape([all(a>0)],[2,3,4],pad=[.false.]))'//nl//'end program'
 call run_ok(src,'mixed nested owners')
 print *,'ANY ALL rank3 fresh native checks:',checks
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
 integer function find_root()result(x)
 integer::j
 x=0
 do j=1,p%ne
 if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op==op)x=j
 enddo
 call expect(x>0,'root identity')
 end function
 subroutine logical_value(v,w)
 type(value_t),intent(in)::v
 logical,intent(in)::w
 call expect(v%tag==ty_logical.and.v%real_kind==4,'logical result type')
 call expect(v%l.eqv.w,'logical axis oracle')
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
 print *,label,' which=',which,' mode=',mode,' mutation=',m,' dim=',dim,' empty=',empty
 if(allocated(d%message))print *,d%message
 error stop 1
 endif
 end subroutine
end program
