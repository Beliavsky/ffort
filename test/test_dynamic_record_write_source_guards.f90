! SPDX-License-Identifier: MIT
program test_dynamic_record_write_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module stats_m'//nl//'implicit none'//nl// &
        'type :: row'//nl//'real(8)::mean,sd'//nl//'end type'//nl//'contains'//nl// &
        'subroutine emit(rec,other)'//nl//'type(row),intent(in)::rec,other'//nl// &
        'integer::iu,other_unit'//nl//'character(50)::layout,other_fmt'//nl// &
        'iu=6'//nl//'other_unit=6'//nl//"layout='(2f6.2)'"//nl//"other_fmt='(2f6.2)'"//nl// &
        "if(layout/='') write(iu,layout) rec"//nl//'end subroutine'//nl//'end module'//nl// &
        'program demo'//nl//'use stats_m,only:row,emit'//nl//'implicit none'//nl// &
        'type(row)::sample,backup'//nl//'sample=row(1.25_8,-2.0_8)'//nl// &
        'backup=row(9.0_8,8.0_8)'//nl//'call emit(sample,backup)'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,pc,root,unit_expr,fmt_expr,other,other_fmt,other_unit
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse dynamic formatted all-REAL8 record output')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest exact readonly record, local format and local unit source roles')
    other=0;other_fmt=0;other_unit=0;pc=0
    do j=1,p%ns
        if(p%symbols(j)%name=='other')other=j
        if(p%symbols(j)%name=='other_fmt')other_fmt=j
        if(p%symbols(j)%name=='other_unit')other_unit=j
    end do
    do j=1,p%nc
        if(p%code(j)%op==op_print)pc=j
    end do
    call expect(min(pc,other,other_fmt,other_unit)>0,'exact lexical witnesses found')
    root=p%code(pc)%items(1)
    fmt_expr=p%code(pc)%format_expr
    unit_expr=p%code(pc)%a
    call expect(dynamic_formatted_record_width(p,p%code(pc),root)==2,'two REAL8 fields')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(root)%symbol=other
        case(2)
            bad%expressions(fmt_expr)%symbol=other_fmt
        case(3)
            bad%expressions(unit_expr)%symbol=other_unit
            bad%code(pc)%symbol=other_unit
        case(4)
            bad%expressions(root)%column=bad%expressions(root)%column+1
        case(5)
            bad%expressions(fmt_expr)%column=bad%expressions(fmt_expr)%column+1
        case(6)
            bad%expressions(unit_expr)%column=bad%expressions(unit_expr)%column+1
        case(7)
            bad%expressions(root)%parenthesized=.true.
        case(8)
            bad%code(pc)%advance_mode=1
        end select
        if(trial<=6)call expect(dynamic_formatted_record_width(bad,bad%code(pc),root)==2, &
            'source mutation keeps the same runtime width proof')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject changed lexical source binding, occurrence or metadata')
    end do
    print '(a)','PASS: eight dynamic formatted record WRITE source mutations'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',message
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
