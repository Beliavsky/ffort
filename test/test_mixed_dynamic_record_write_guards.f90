! SPDX-License-Identifier: MIT
program test_mixed_dynamic_record_write_guards
    use fi_ir, only: program_t,diagnostic_t,op_print,valid_record_output_items,has_dynamic_formatted_record_items
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character,parameter::nl=achar(10)
    character(*),parameter::source= &
        'module m'//nl// &
        'type model'//nl// &
        'real(8) :: r2, rmse'//nl// &
        'end type'//nl// &
        'contains'//nl// &
        'subroutine emit()'//nl// &
        'integer :: iu, ideg, i1'//nl// &
        'character(100) :: fmt'//nl// &
        'type(model) :: xreg'//nl// &
        'real(8) :: coeff(0:2), std_err(0:2)'//nl// &
        'iu=6'//nl// &
        'ideg=2'//nl// &
        'i1=1'//nl// &
        'fmt="(i0,1000(1x,f10.4))"'//nl// &
        'xreg%r2=0.625_8'//nl// &
        'xreg%rmse=0.5_8'//nl// &
        'coeff=1.0_8'//nl// &
        'std_err=2.0_8'//nl// &
        'write(iu,fmt) ideg,xreg,coeff(i1:), & ! genuine continuation'//nl// &
        '    & std_err(i1:)'//nl// &
        'end subroutine'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        'use m, only:emit'//nl// &
        'call emit()'//nl// &
        'end program'//nl
    type(program_t)::p,q
    type(diagnostic_t)::d
    integer::pc,j,t,r

    call parse_subset(source,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source verify')
    pc=0
    do j=1,p%nc
        if(p%code(j)%op==op_print.and.has_dynamic_formatted_record_items(p,p%code(j)))pc=j
    end do
    call expect(pc/=0,'qualified output instruction')

    q=p
    q%code(pc)%items(3:4)=p%code(pc)%items([4,3])
    call expect(valid_record_output_items(q,q%code(pc)),'shape gates alone accept swapped vector order')
    call verify_frontend(source,q,d)
    call expect(d%code/=0,'source rejects reordered vector items')

    d=diagnostic_t();q=p
    r=q%code(pc)%items(2)
    q%expressions(r)%column=q%expressions(r)%column+1
    call expect(valid_record_output_items(q,q%code(pc)),'shape gates alone accept forged bare record location')
    call verify_frontend(source,q,d)
    call expect(d%code/=0,'source rejects forged record position')

    d=diagnostic_t();q=p
    r=q%code(pc)%items(4)
    t=q%expressions(r)%left
    q%expressions(t)%line=q%expressions(t)%line+1
    call expect(valid_record_output_items(q,q%code(pc)),'shape gates alone accept forged selector location')
    call verify_frontend(source,q,d)
    call expect(d%code/=0,'source rejects forged section selector position')

    d=diagnostic_t();q=p
    q%code(pc)%items(3)=q%code(pc)%items(4)
    call expect(.not.valid_record_output_items(q,q%code(pc)),'reject one reused staged expression root')

    d=diagnostic_t();q=p
    r=q%code(pc)%items(2)
    t=q%expressions(r)%symbol
    q%symbols(t)%is_target=.true.
    call expect(.not.valid_record_output_items(q,q%code(pc)),'reject TARGET record owner')

    print '(a)', 'PASS: mixed dynamic record WRITE source and five guards'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        print '(a)',message
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
