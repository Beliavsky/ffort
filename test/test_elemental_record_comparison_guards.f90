! SPDX-License-Identifier: MIT
program test_elemental_record_comparison_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src= &
        'module item_m'//nl//'implicit none'//nl// &
        'type :: item'//nl//'integer::k=1'//nl//'integer::undefined'//nl//'end type'//nl// &
        'interface operator(==)'//nl//'module procedure eq_value'//nl//'end interface operator(.eq.)'//nl// &
        'contains'//nl//'elemental logical function eq_value(l,r)'//nl//'type(item),intent(in)::l,r'//nl// &
        'eq_value=l%k==r%k'//nl//'end function'//nl//'end module'//nl// &
        'program p'//nl//'use item_m,only:item,operator(.eq.)'//nl//'implicit none'//nl// &
        'type(item),allocatable::a(:,:),b(:,:),alt(:,:)'//nl//'logical::yes(2,3)'//nl// &
        'allocate(a(2,3),b(3:4,-1:1),alt(2,3))'//nl// &
        'yes=a.eq.b'//nl//'if(count(yes)/=6)error stop 80'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::i,root,alt,trial
    trial=0
    call parse_subset(src,p,d)
    call require(d%code==0,'parse')
    call verify_frontend(src,p,d)
    call require(d%code==0,'producer proof')
    call execute_program(p,d)
    call require(d%code==0,'exact rank-two evaluation')
    root=0;alt=0
    do i=1,p%ne
        if(valid_elemental_record_comparison(p,i))root=i
    end do
    do i=1,p%ns
        if(p%symbols(i)%name=='alt')alt=i
    end do
    call require(root>0.and.alt>0,'verify exact array comparison root')
    do trial=1,4
        bad=p
        select case(trial)
        case(1)
            bad%expressions(bad%expressions(root)%args(1))%symbol=alt
            call require(valid_elemental_record_comparison(bad,root),'substituted same-profile nominal owner')
        case(2)
            bad%expressions(root)%column=bad%expressions(root)%column+1
            call require(valid_elemental_record_comparison(bad,root),'forged source offset remains ABI-well-typed')
        case(3)
            bad%expressions(root)%left=bad%expressions(root)%right
            call require(.not.valid_elemental_record_comparison(bad,root),'inconsistent operand identities')
        case(4)
            bad%operators(1)%is_public=.false.
            call require(.not.valid_elemental_record_comparison(bad,root),'private operator cannot authorize array ABI')
        end select
        if(trial>2) cycle
        d=diagnostic_t()
        call verify_frontend(src,bad,d)
        call require(d%code/=0,'independent source rejects spoofed operand or token')
    end do
    print '(a)','PASS: elemental derived comparison native guards'
contains
    subroutine require(ok,msg)
        logical,intent(in)::ok
        character(*),intent(in)::msg
        if(ok)return
        print '(i0,2a)',trial,': ',msg
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
