! SPDX-License-Identifier: MIT
program test_atanh_intrinsic
    use, intrinsic::iso_fortran_env,only:int64,real32,real64
    use, intrinsic::ieee_arithmetic,only:ieee_value,ieee_quiet_nan,ieee_positive_inf,ieee_is_negative
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    use fi_runtime,only:execute_program,evaluate_constant
    implicit none
    type(program_t)::p
    type(diagnostic_t)::d
    type(value_t)::v
    type(expr_t),allocatable::saved_expr(:)
    type(symbol_t),allocatable::saved_symbols(:)
    character(*),parameter::nl=new_line('a')
    character(9),parameter::names(1)=[character(9)::'atanh']
    character(:),allocatable::source,name,expr,call_text,decl,arg,suffix
    integer::family,rk,form,mutation,e,a,k,j,checks,nmut,outkind
    checks=0
    do family=1,1
      name=trim(names(family))
      do rk=4,8,4
        suffix='';if(rk==8)suffix='d0'
        arg='-0.5'
        arg=arg//suffix
        decl='real';if(rk==8)decl='real(8)'
        do form=1,3
          if(form==4.and.family>2)cycle
          call_text=name//'('//arg//')';outkind=rk
          if(form==3)call_text=name//'(z)'
          expr=call_text;if(form==2)expr='kind('//call_text//')'
          source='program p'//nl//'implicit none'//nl
          if(form==3)source=source//decl//'::z(0,2,3)'//nl
          source=source//'print *,'//expr//nl//'end program'
          nmut=36
          do mutation=0,nmut
            call parse_subset(source,p,d);call expect(d%code==0,'baseline parse')
            e=0
            do j=1,p%ne
              if(p%expressions(j)%op==name)e=j
            end do
            call expect(e>0,'intrinsic occurrence')
            a=p%expressions(e)%args(1)
            select case(mutation)
            case(1);p%expressions(e)%typ=ty_integer
            case(2);p%expressions(e)%real_kind=16
            case(3);p%expressions(e)%rank=4
            case(4);p%expressions(e)%extent=77
            case(5);p%expressions(e)%dims=[1_int64,2_int64,3_int64]
            case(6);p%expressions(e)%intrinsic_mask=1
            case(7);p%expressions(e)%args=[integer::]
            case(8);p%expressions(e)%args=[p%expressions(e)%args,a]
            case(9);deallocate(p%expressions(e)%args)
            case(10);p%expressions(e)%args(1)=0
            case(11);p%expressions(e)%args(1)=p%ne+1
            case(12);p%expressions(e)%args(1)=e
            case(13);p%expressions(a)%typ=ty_integer
            case(14);p%expressions(a)%real_kind=16
            case(15);p%expressions(a)%rank=4
            case(16)
              if(form==3)then
                p%symbols(p%expressions(a)%symbol)%real_kind=12-rk
              else
                ! Unary minus may wrap the literal.
                k=a
                if(p%expressions(k)%kind==ex_unary)k=p%expressions(k)%left
                p%expressions(k)%value%real_kind=12-rk
              end if
            case(17);p%expressions(a)%extent=99
            case(18);p%expressions(a)%dims=[9_int64,9_int64,9_int64]
            case(19);p%expressions(e)%real_kind=12-outkind
            case(20);p%expressions(e)%left=a
            case(21);p%expressions(e)%character_len=9
            case(22);p%expressions(e)%length_expr=a
            case(23);p%expressions(e)%generic_id=1
            case(24);p%expressions(e)%value%tag=ty_real
            case(25);p%expressions(e)%third=a
            case(26);p%expressions(e)%value%real_kind=8
            case(27);p%expressions(e)%value%i=1
            case(28);p%expressions(e)%value%r=1d0
            case(29);p%expressions(e)%value%l=.true.
            case(30);p%expressions(e)%value%s='hidden'
            case(31);allocate(p%expressions(e)%value%record)
            case(32);p%expressions(e)%constructor_owner=1
            case(33);p%expressions(e)%bound_type=1
            case(34);p%expressions(e)%right3=a
            case(35);p%expressions(e)%triplet(1)=.false.
            case(36);p%expressions(a)%character_len=0
            end select
            call verify_frontend(source,p,d)
            call expect((d%code==0).eqv.(mutation==0),'adapter guard')
            d=diagnostic_t();call execute_program(p,d)
            call expect((d%code==0).eqv.(mutation==0),'runtime guard')
            k=p%ne+1;p%ne=k
            p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
            d=diagnostic_t();call evaluate_constant(p,k,v,d)
            call expect((d%code==0).eqv.(mutation==0),'KIND guard')
            if(mutation==0)call expect(v%i==outkind,'result kind')
          end do
        end do
      end do
    end do
    ! Public malformed argument storage must be rejected before indexing.
    call parse_subset('program p'//nl//'print *,atanh(1d0)'//nl//'end program',p,d)
    call expect(d%code==0,'argument storage fixture')
    e=p%code(1)%items(1);a=p%expressions(e)%args(1)
    deallocate(p%expressions(e)%args)
    allocate(p%expressions(e)%args(0:0));p%expressions(e)%args(0)=a
    call evaluate_constant(p,e,v,d)
    call expect(d%code/=0,'noncanonical argument lower bound rejected')
    d=diagnostic_t()
    call verify_frontend('program p'//nl//'print *,atanh(1d0)'//nl//'end program',p,d)
    call expect(d%code/=0,'adapter rejects noncanonical argument lower bound')
    d=diagnostic_t();call execute_program(p,d)
    call expect(d%code/=0,'execution rejects noncanonical argument lower bound')
    k=p%ne+1;p%ne=k
    p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
    d=diagnostic_t();call evaluate_constant(p,k,v,d)
    call expect(d%code/=0,'KIND rejects noncanonical argument lower bound')
    ! Indirect cycles share the structural walk's marks rather than restarting
    ! validation recursively with fresh marks.
    call parse_subset('program p'//nl//'print *,atanh(1d0)'//nl//'end program',p,d)
    call expect(d%code==0,'cycle fixture parse')
    e=p%code(1)%items(1);k=p%ne+1;p%ne=k
    p%expressions(k)=p%expressions(e)
    p%expressions(k)%args(1)=e;p%expressions(e)%args(1)=k
    call execute_program(p,d)
    call expect(d%code/=0,'indirect operand cycle rejected')
    ! Nonfinite public-IR values are rejected only when evaluated. KIND remains
    ! a structural inquiry and does not read an otherwise valid data value.
    do family=1,1
      name=trim(names(family))
      do j=1,2
        call parse_subset('program p'//nl//'print *,'//name//'(1d0)'//nl//'end program',p,d)
        call expect(d%code==0,'nonfinite fixture parse')
        e=p%code(1)%items(1);a=p%expressions(e)%args(1)
        if(j==1)p%expressions(a)%value%r=ieee_value(0d0,ieee_quiet_nan)
        if(j==2)p%expressions(a)%value%r=ieee_value(0d0,ieee_positive_inf)
        call execute_program(p,d)
        call expect(d%code/=0,'nonfinite evaluated value rejected')
        k=p%ne+1;p%ne=k
        p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
        d=diagnostic_t();call evaluate_constant(p,k,v,d)
        call expect(d%code==0.and.v%i==8,'KIND does not evaluate nonfinite data')
      end do
    end do
    call value_check('atanh(0d0)',0.0_real64,8)
    call value_check('atanh(0.0)',0.0_real64,4)
    ! Endpoints and outside values are excluded by the finite-result subset.
    do j=1,5
      call parse_subset('program p'//nl//'print *,atanh(1d0)'//nl//'end program',p,d)
      call expect(d%code==0,'pole parse')
      e=p%code(1)%items(1);a=p%expressions(e)%args(1)
      select case(j)
      case(1);p%expressions(a)%value%r=1d0
      case(2);p%expressions(a)%value%r=-1d0
      case(3);p%expressions(a)%value%r=-2d0
      case(4);p%expressions(a)%value%r=-huge(0d0)
      case(5);p%expressions(a)%value%r=172d0
      end select
      call execute_program(p,d);call expect(d%code/=0,'finite subset rejection')
    end do
    source='program p'//nl//'print *,atanh(x=1d0),atanh(x=2d0)'//nl//'end program'
    call parse_subset(source,p,d);call expect(d%code==0,'source binding parse')
    e=p%code(1)%items(1);k=p%code(1)%items(2)
    a=p%expressions(e)%args(1);p%expressions(e)%args(1)=p%expressions(k)%args(1)
    p%expressions(k)%args(1)=a
    call verify_frontend(source,p,d);call expect(d%code/=0,'same-type source binding')
    ! Inactive leaf payloads and nested argument storage are checked before
    ! generic walkers can inspect the tree, including unevaluated KIND.
    do mutation=1,5
      source='program p'//nl//'print *,atanh(-0.5d0)'//nl//'end program'
      call parse_subset(source,p,d);call expect(d%code==0,'leaf cache parse')
      e=p%code(1)%items(1);a=p%expressions(e)%args(1);j=p%expressions(a)%left
      select case(mutation)
      case(1);p%expressions(j)%value%i=1
      case(2);p%expressions(j)%value%l=.true.
      case(3);p%expressions(j)%value%s='hidden'
      case(4);allocate(p%expressions(j)%value%record)
      case(5);p%expressions(j)%value%tag=ty_integer
      end select
      call verify_frontend(source,p,d);call expect(d%code/=0,'leaf cache adapter')
      d=diagnostic_t();call execute_program(p,d);call expect(d%code/=0,'leaf cache runtime')
      k=p%ne+1;p%ne=k;p%expressions(k)=expr_t(kind=ex_call,op='kind',typ=ty_integer,args=[e])
      d=diagnostic_t();call evaluate_constant(p,k,v,d);call expect(d%code/=0,'leaf cache KIND')
    end do
    source='program p'//nl//'print *,atanh(abs(0.5d0))'//nl//'end program'
    call parse_subset(source,p,d);call expect(d%code==0,'nested storage parse')
    e=p%code(1)%items(1);a=p%expressions(e)%args(1);j=p%expressions(a)%args(1)
    deallocate(p%expressions(a)%args);allocate(p%expressions(a)%args(0:0));p%expressions(a)%args(0)=j
    call verify_frontend(source,p,d);call expect(d%code/=0,'nested storage adapter')
    d=diagnostic_t();call execute_program(p,d);call expect(d%code/=0,'nested storage runtime')
    ! Public helper container canonicality is independent of other engine gates.
    do mutation=1,4
      source='program p'//nl//'real(8)::a'//nl//'a=1'//nl//'print *,atanh(a)'//nl//'end program'
      call parse_subset(source,p,d);call expect(d%code==0,'container parse')
      do j=1,p%ne
        if(p%expressions(j)%op=='atanh')e=j
      end do
      select case(mutation)
      case(1);deallocate(p%expressions)
      case(2)
        saved_expr=p%expressions;deallocate(p%expressions)
        allocate(p%expressions(0:size(saved_expr)-1));p%expressions=saved_expr
      case(3);deallocate(p%symbols)
      case(4)
        saved_symbols=p%symbols;deallocate(p%symbols)
        allocate(p%symbols(0:size(saved_symbols)-1));p%symbols=saved_symbols
      end select
      call expect(.not.valid_atanh(p,e),'noncanonical container helper')
    end do
    source='program p'//nl//'print *,atanh(1.0)'//nl//'end program'
    call parse_subset(source,p,d);call expect(d%code==0,'REAL4 narrowing parse')
    e=p%code(1)%items(1);a=p%expressions(e)%args(1);p%expressions(a)%value%r=huge(0d0)
    call execute_program(p,d);call expect(d%code/=0,'REAL4 narrowing overflow')
    ! Expanded shared-DAG work and recursion depth are independently bounded.
    do mutation=1,3
      call parse_subset('program p'//nl//'print *,atanh(1d0)'//nl//'end program',p,d)
      call expect(d%code==0,'budget fixture parse')
      e=p%code(1)%items(1);a=p%expressions(e)%args(1)
      if(allocated(saved_expr))deallocate(saved_expr)
      allocate(saved_expr(max(size(p%expressions),p%ne+600)))
      saved_expr(:size(p%expressions))=p%expressions
      call move_alloc(saved_expr,p%expressions)
      nmut=10
      if(mutation==2)nmut=17
      if(mutation==3)nmut=513
      do j=1,nmut
        k=p%ne+1;p%ne=k
        p%expressions(k)=expr_t(kind=ex_binary,op='+',typ=ty_real,real_kind=8,left=a,right=a)
        if(mutation==3)then
          p%expressions(k)%kind=ex_unary;p%expressions(k)%right=0
        end if
        a=k
      end do
      k=p%ne+1;p%ne=k;p%expressions(k)=p%expressions(e);p%expressions(k)%args=[a]
      call expect(valid_atanh(p,k).eqv.(mutation==1),'bounded DAG/depth preflight')
    end do
    ! Signed zeros and the smallest represented subnormals are preserved.
    do rk=4,8,4
      do mutation=1,4
        arg='0.0';if(rk==8)arg='0d0'
        call parse_subset('program p'//nl//'print *,atanh('//arg//')'//nl//'end program',p,d)
        call expect(d%code==0,'tiny fixture parse')
        e=p%code(1)%items(1);a=p%expressions(e)%args(1)
        select case(mutation)
        case(1);p%expressions(a)%value%r=0d0
        case(2);p%expressions(a)%value%r=-0d0
        case default
          if(rk==4)then
            p%expressions(a)%value%r=real(nearest(0.0_real32,1.0_real32),real64)
          else
            p%expressions(a)%value%r=nearest(0.0_real64,1.0_real64)
          end if
          if(mutation==4)p%expressions(a)%value%r=-p%expressions(a)%value%r
        end select
        call evaluate_constant(p,e,v,d);call expect(d%code==0,'tiny evaluate')
        call expect(v%r==p%expressions(a)%value%r,'exact tiny rounded value')
        call expect(ieee_is_negative(v%r).eqv.ieee_is_negative(p%expressions(a)%value%r),'exact tiny sign')
      end do
    end do
    print *, 'PASS ATANH native assertions:',checks
contains
    subroutine value_check(text,want,kind_value)
      character(*),intent(in)::text
      real(real64),intent(in)::want
      integer,intent(in)::kind_value
      integer::index
      call parse_subset('program p'//nl//'print *,'//text//nl//'end program',p,d)
      call expect(d%code==0,'boundary parse')
      index=p%code(1)%items(1)
      call evaluate_constant(p,index,v,d)
      call expect(d%code==0,'boundary evaluation')
      call expect(v%r==want.and.v%real_kind==kind_value.and.v%tag==ty_real,'boundary result')
    end subroutine
    subroutine expect(ok,label)
      logical,intent(in)::ok
      character(*),intent(in)::label
      checks=checks+1
      if(ok)return
      print *,name,rk,form,mutation,label
      if(allocated(d%message))print *,d%message
      error stop 'real rounding/inverse invariant failure'
    end subroutine
end program
