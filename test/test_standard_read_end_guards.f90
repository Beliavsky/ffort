! SPDX-License-Identifier: MIT
program test_standard_read_end_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, standard_input_t
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: diag
    type(standard_input_t) :: input
    integer :: i, j, r, label, counted, bare, branch, back
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program outer'//nl//'implicit none'//nl// &
        'integer::n,i,total'//nl//'total=0'//nl//'do'//nl//'read(*,*,end=80)n'//nl// &
        'do i=1,n'//nl//'if(i>=1)total=total+i'//nl//'end do'//nl//'end do'//nl// &
        '80 write(*,*) total'//nl//'if(total/=6)error stop'//nl//'end program'
    do i=0,9
        call parse_subset(source,p,diag)
        call expect(diag%code==0,'parse MAIN read END')
        r=0;label=0;counted=0;bare=0;branch=0
        do j=1,p%nc
            if(p%code(j)%op==op_read_external)r=j
            if(p%code(j)%op==op_do.and.p%code(j)%d==0)counted=j
            if(p%code(j)%op==op_do.and.p%code(j)%d==1)bare=j
            if(p%code(j)%op==op_branch.and.branch==0)branch=j
        end do
        call expect(min(r,counted,bare,branch)>0,'statement identities')
        label=p%code(r)%end_target
        call expect(label>r.and.label<=p%nc,'forward END identity')
        back=p%code(bare)%target-1
        select case(i)
        case(1)
            p%code(r)%end_target=branch
        case(2)
            p%code(label)%statement_label=81
        case(3)
            p%code(branch)%target=label
        case(4)
            p%code(branch)%a=p%code(r)%end_expr
        case(5)
            p%code(label)%format='(i3)'
        case(6)
            p%code(bare)%d=0
            p%code(bare)%a=p%code(counted)%a
            p%code(bare)%b=p%code(counted)%b
            p%code(bare)%symbol=p%code(counted)%symbol
            p%code(back)%d=0
            p%code(back)%symbol=p%code(counted)%symbol
        case(7)
            p%code(back)%target=bare
        case(8)
            p%code(r)%err_expr=p%code(r)%end_expr
        case(9)
            p%code(label)%goto_label=.true.
        end select
        call verify_frontend(source,p,diag)
        call expect((diag%code==0).eqv.(i==0),'independent source proof')
        input=standard_input_t(data='3'//nl)
        diag=diagnostic_t()
        call execute_program(p,diag,standard_input=input)
        call expect((diag%code==0).eqv.(i==0),'runtime transfer proof')
    end do
    print *, 'PASS: standard-input END metadata guards'
contains
    subroutine expect(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        if(ok)return
        print *, i, ': ', label
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
