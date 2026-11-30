! SPDX-License-Identifier: MIT
program test_continued_legacy_formal_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module lab_m'//nl//'contains'//nl// &
        'subroutine touch( &'//nl//'  & npt, &'//nl//'  & xpt)'//nl// &
        'implicit real(8)(a-h,o-z)'//nl//'dimension xpt(npt,*)'//nl// &
        'xpt(2,2)=xpt(2,2)+10.0_8'//nl//'end subroutine'//nl//'end module'//nl// &
        'program demo'//nl//'use lab_m,only:touch'//nl//'implicit none'//nl// &
        'real(8)::bank(-1:4)'//nl//'bank=1.0_8'//nl//'call touch(2,bank(-1))'//nl//'end program'
    type(program_t)::p,bad,fresh
    type(diagnostic_t)::d
    character(:),allocatable::shifted
    integer::j,leader,array,trial,at
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'compile both inferred formals at distinct physical continuation lines')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'baseline source proof')
    leader=0;array=0
    do j=1,p%ns
        if(p%symbols(j)%name=='npt')leader=j
        if(p%symbols(j)%name=='xpt')array=j
    end do
    call expect(min(leader,array)>0,'native IR witnesses found')
    call expect(p%symbols(leader)%intentless_lead_implicit.and.p%symbols(array)%intentless_implicit, &
        'independently inferred integer and real')
    do trial=1,4
        bad=p
        select case(trial)
        case(1)
            bad%symbols(leader)%line=bad%symbols(array)%line
        case(2)
            bad%symbols(array)%line=bad%symbols(leader)%line
        case(3)
            bad%symbols(leader)%column=bad%symbols(leader)%column+1
        case(4)
            bad%symbols(array)%column=bad%symbols(array)%column+1
        end select
        call expect(valid_intentless_vectors(bad),'IR remains structurally viable; only source position changes')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject wrong continued formal physical line or column')
    end do
    trial=5
    at=index(source,'& xpt)')
    call expect(at>0,'find exact raw continuation token')
    shifted=source(:at+1)//' '//source(at+2:)
    d=diagnostic_t()
    call parse_subset(shifted,fresh,d)
    call expect(d%code==0,'only whitespace moved; source still valid')
    call verify_frontend(shifted,fresh,d)
    call expect(d%code==0,'rewritten source accepts its own authenticated IR')
    d=diagnostic_t()
    call verify_frontend(shifted,p,d)
    call expect(d%code/=0,'reject previous source cache against shifted valid raw token')
    print '(a)','PASS: five continued legacy formal source mutations'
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
