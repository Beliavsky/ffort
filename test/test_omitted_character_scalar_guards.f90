! SPDX-License-Identifier: MIT
program test_omitted_character_scalar_guards
    use, intrinsic::iso_fortran_env, only:error_unit
    use fi_ir
    use fi_parser, only:parse_subset
    use fi_frontend, only:verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::src='module passive'//nl//'implicit none'//nl//'contains'//nl// &
      'subroutine copy(value,answer)'//nl//'character(len=*)::value,answer'//nl//'answer=value'//nl// &
      'end subroutine'//nl//'integer function width(text) result(n)'//nl//'character(*)::text'//nl// &
      'n=len(text)'//nl//'end function'//nl//'end module'//nl//'program demo'//nl// &
      'use passive,only:copy,width'//nl//'implicit none'//nl//'character(8)::one,spare'//nl// &
      'integer::n'//nl//'one="old"'//nl//'n=width(spare)'//nl//'call copy((one),one)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,s,copy_pc,root,actual,spare
    trial=0
    call parse_subset(src,p,d)
    call expect(d%code==0,'parse handwritten assumed-length formals')
    call verify_frontend(src,p,d)
    call expect(d%code==0,'verify scoped CHAR declaration and detached actual')
    s=0;copy_pc=0;spare=0
    do root=1,p%ns
        if(p%symbols(root)%name=='answer')s=root
        if(p%symbols(root)%name=='spare')spare=root
    end do
    do root=1,p%nc
        if(p%code(root)%op==op_call)copy_pc=root
    end do
    call expect(min(s,spare,copy_pc)>0,'fixture identity')
    call expect(p%symbols(s)%dummy_intent==0.and.p%symbols(s)%intentless_effect==3, &
      'source omission is separate from effect')
    actual=p%code(copy_pc)%items(1)
    do trial=1,5
        bad=p
        select case(trial)
        case(1)
            bad%symbols(s)%character_len=3
        case(2)
            bad%symbols(s)%dummy_intent=2
        case(3)
            bad%expressions(actual)%parenthesized=.false.
        case(4)
            root=bad%code(copy_pc)%items(2)
            bad%expressions(root)%symbol=spare
        case(5)
            bad%symbols(s)%intentless_effect=1
        end select
        d=diagnostic_t()
        call verify_frontend(src,bad,d)
        call expect(d%code/=0,'reject fixed/assumed drift, alias, occurrence or effect forgery')
    end do
    print '(a)','PASS: five omitted CHARACTER source/effect guards'
contains
    subroutine expect(ok,note)
        logical,intent(in)::ok
        character(*),intent(in)::note
        if(ok)return
        write(error_unit,'(i0,1x,a)')trial,note
        if(allocated(d%message))write(error_unit,'(a)') d%message
        stop 1
    end subroutine
end program
