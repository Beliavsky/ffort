! SPDX-License-Identifier: MIT
program test_composed_external_sections
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program,input_unit_t
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl// &
        'integer, parameter :: iu=27'//nl//'integer :: hi, ios, a(6)'//nl// &
        'a=-8'//nl//'hi=5'//nl//'read(iu,*,iostat=ios) a(1:hi:2),a(2:6:2)'//nl// &
        'if(ios/=0.or.any(a/=[11,21,13,23,15,25])) error stop 1'//nl//'end program'//nl
    type(program_t) :: p,q
    type(diagnostic_t) :: d
    type(input_unit_t) :: inputs(1)
    integer :: pc,k,j,n,a,b,hi,step,stat
    logical :: composed, ok
    pc=0;j=0;n=0
    call parse_subset(source,p,d)
    call require(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call require(d%code==0,'attest')
    do k=1,p%nc
        if(p%code(k)%op==op_read_external)pc=k
    end do
    call require(pc>0,'find READ')
    a=p%code(pc)%items(1);b=p%code(pc)%items(2);hi=p%expressions(a)%right;step=p%expressions(a)%stride
    stat=p%expressions(p%code(pc)%b)%symbol
    ok=valid_external_read(p,p%code(pc),composed)
    call require(ok.and.composed,'validate mixed section loop')
    call bind()
    call execute_program(p,d,input_units=inputs)
    call require(d%code==0,'run disjoint sections')
    do j=1,8
        q=p
        select case(j)
        case(1);q%expressions(a)%rank=2
        case(2);q%expressions(a)%triplet(2)=.true.
        case(3);q%expressions(a)%right2=step
        case(4);q%expressions(a)%left=a
        case(5);q%expressions(hi)%symbol=stat
        case(6);q%expressions(a)%stride=huge(0)
        case(7);q%expressions(a)%parenthesized=.true.
        case(8);q%expressions(a)%value%i=1
        end select
        ok=valid_external_read(q,q%code(pc),composed)
        call require(.not.ok.and..not.composed,'reject malformed metadata')
        d=diagnostic_t()
        call verify_frontend(source,q,d)
        call require(d%code/=0,'reject malformed source binding')
    end do
    q=p
    q%code(pc)%items=[b,a]
    ok=valid_external_read(q,q%code(pc),composed)
    call require(ok.and.composed,'reverse order remains structurally legal')
    d=diagnostic_t()
    call verify_frontend(source,q,d)
    call require(d%code/=0,'reject changed source order')
    q=p
    q%expressions(hi)%column=q%expressions(hi)%column+1
    ok=valid_external_read(q,q%code(pc),composed)
    call require(ok.and.composed,'structural proof ignores span')
    d=diagnostic_t()
    call verify_frontend(source,q,d)
    call require(d%code/=0,'reject changed bound occurrence')
    q=p
    q%code(pc)%items=[a,a]
    d=diagnostic_t()
    call bind()
    call execute_program(q,d,input_units=inputs)
    call require(d%code/=0,'runtime rejects actual overlap')
    call require(inputs(1)%position==1.and..not.inputs(1)%endfile,'overlap does not consume input')
    write(error_unit,'(a,i0)')'PASS: composed external section assertions: ',n
contains
    subroutine bind()
        inputs(1)=input_unit_t(unit=27,data='11,13,15,21,23,25'//nl)
    end subroutine
    subroutine require(matches,label)
        logical,intent(in)::matches
        character(*),intent(in)::label
        n=n+1
        if(matches)return
        write(error_unit,'(a,i0,2a)')'FAIL ',j,': ',label
        if(allocated(d%message))write(error_unit,'(a)')d%message
        error stop 1
    end subroutine
end program
