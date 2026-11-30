! SPDX-License-Identifier: MIT
program test_continued_character_literal_source_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: sample='program guarded'//nl//'implicit none'//nl// &
        'character(18) :: x'//nl//"x='don''t  &"//nl// &
        '! ignored delimiters '' and & here'//nl// &
        ' '//nl//"     & !now'"//nl//"if(trim(x)/=""don't   !now"") error stop"//nl//'end program'
    type(program_t) :: ir
    type(diagnostic_t) :: d
    integer :: mode,j,r,checks
    checks=0
    do mode=0,2
        call parse_subset(sample,ir,d)
        call require(d%code==0,'parse')
        r=0
        do j=1,ir%ne
            if(ir%expressions(j)%kind/=ex_literal.or.ir%expressions(j)%typ/=ty_character)cycle
            if(ir%expressions(j)%line==4)r=j
        end do
        call require(r>0,'literal retains opening source line')
        call require(ir%expressions(r)%column==3,'opening column')
        call require(ir%expressions(r)%value%s=="don't   !now",'preserves blanks/exclamation/doubled quote')
        select case(mode)
        case(1)
            ! Same length and type; only independent source value verification can detect this.
            ir%expressions(r)%value%s="don't   ?now"
        case(2)
            ir%expressions(r)%line=7
        end select
        call verify_frontend(sample,ir,d)
        call require((d%code==0).eqv.(mode==0),'independent source attestation')
    end do
    print *, 'PASS: continued literal source guards:', checks
contains
    subroutine require(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        checks=checks+1
        if(ok)return
        print *,mode,label
        if(allocated(d%message))print *,d%message
        error stop 'continued character literal source guard failed'
    end subroutine
end program
