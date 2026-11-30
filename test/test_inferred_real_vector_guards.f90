! SPDX-License-Identifier: MIT
program test_inferred_real_vector_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'use, intrinsic :: iso_fortran_env, only: wp=>real64'//nl//'contains'//nl// &
        'subroutine edit(x)'//nl//'implicit real(wp)(a-h,o-z)'//nl//'dimension x(*)'//nl// &
        'x(2)=x(2)+2.0_8'//nl//'x(4)=77.0_8'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:edit'//nl//'implicit none'//nl// &
        'real(8) :: bank(-3:1)'//nl//'bank(-2)=20.0_8'//nl//'bank(-1)=41.0_8'//nl//'bank(1)=75.0_8'//nl// &
        'call edit(bank)'//nl//'if(bank(-2)/=22.0_8.or.bank(-1)/=41.0_8.or.bank(0)/=77.0_8.or.bank(1)/=75.0_8) error stop 3'//nl// &
        'end program'
    character(:),allocatable::wrong_source
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::pc,s,f,j,trial,anchor
    trial=0;pc=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'baseline parses')
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
    end do
    call expect(pc>0,'direct CALL found')
    f=p%code(pc)%symbol
    s=p%procedures(f)%args(1)
    call expect(p%symbols(s)%dummy_intent==0,'written INTENT was not invented')
    call expect(p%symbols(s)%intentless_vector.and.p%symbols(s)%intentless_implicit,'inferred lane flags')
    call expect(p%symbols(s)%intentless_effect==3,'writable leaf independently proved')
    call expect(valid_intentless_vectors(p),'valid inferred metadata')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'exact producer shape and source map agree')
    call execute_program(p,d)
    call expect(d%code==0,'same dirty copyback for inferred REAL')
    do trial=1,7
        bad=p
        select case(trial)
        case(1)
            bad%symbols(s)%intentless_implicit=.false.
        case(2)
            bad%symbols(s)%intentless_vector=.false.
        case(3)
            bad%symbols(s)%real_kind=4
        case(4)
            bad%symbols(s)%name='index'
        case(5)
            bad%symbols(s)%dimension_line=bad%procedures(f)%implicit_real_line
        case(6)
            bad%symbols(s)%intentless_effect=1
        case(7)
            bad%symbols(s)%dummy_intent=2
        end select
        call expect(.not.valid_intentless_vectors(bad),'reject forged proof metadata')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'frontend refuses forged metadata')
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'runtime refuses forged metadata')
    end do
    anchor=index(source,'wp=>real64')
    call expect(anchor>0,'retained ISO alias source anchor')
    wrong_source=source(:anchor+7)//'32'//source(anchor+10:)
    d=diagnostic_t()
    call verify_frontend(wrong_source,p,d)
    call expect(d%code/=0,'same IR rejects a changed source ISO kind import')
    print '(a)','PASS: scoped inferred REAL dirty copyback and eight source/metadata guards'
contains
    subroutine expect(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        print '(a,i0,2a)','case ',trial,': ',what
        if(allocated(d%message)) print '(a)',d%message
        error stop 1
    end subroutine
end program
