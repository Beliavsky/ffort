program test_three_index_forall_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='program p'//nl//'implicit none'//nl// &
        'integer :: a(2,2,2), i, j, k'//nl//'i=21; j=22; k=23'//nl//'a=0'//nl// &
        'forall(i=1:2,j=1:2,k=1:2) a(i,j,k)=i+2*j+4*k'//nl// &
        'if(a(2,2,2)/=14.or.i/=21.or.j/=22.or.k/=23) error stop 1'//nl//'end program'//nl
    type(program_t) :: p,q
    type(diagnostic_t) :: d
    integer :: entry,body,k,checks
    checks=0;entry=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse untouched source')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest untouched source')
    do k=1,p%nc
        if(p%code(k)%op==op_forall)entry=k
    end do
    call expect(entry>0,'locate FORALL')
    body=entry+1
    call expect(valid_three_index_forall_target(p,p%code(body)),'untouched target structurally valid')
    call execute_program(p,d)
    call expect(d%code==0,'untouched program executes')

    q=p;q%code(entry)%items(9)=p%code(entry)%items(5)
    call reject_runtime('duplicate index in third slot','duplicate FORALL index')
    call reject_frontend('duplicate index in third slot')
    q=p;q%code(entry)%items(10)=p%code(body)%third
    call reject_runtime('third lower bound references third index','cannot reference an index in the same header')
    call reject_frontend('third lower bound references third index')
    q=p;q%code(body)%third=0
    call expect(.not.valid_three_index_forall_target(q,q%code(body)),'missing third target bound')
    call reject_runtime('missing third target bound','Three-index FORALL')
    call reject_frontend('missing third target bound')
    q=p;q%code(body)%third=p%code(body)%b
    call expect(valid_three_index_forall_target(q,q%code(body)),'different third target structurally valid')
    call reject_frontend('structurally plausible third target substitution')
    call reject_runtime('different third target duplicates','more than once')
    write(*,'(a,i0)') 'three-index FORALL guard checks: ',checks
contains
    subroutine reject_runtime(label,detail)
        character(*),intent(in)::label,detail
        d=diagnostic_t()
        call execute_program(q,d)
        call expect(d%code/=0,label//': runtime rejection')
        call expect(allocated(d%message),label//': runtime diagnostic')
        call expect(index(d%message,detail)>0,label//': runtime rejection reason')
    end subroutine reject_runtime
    subroutine reject_frontend(label)
        character(*),intent(in)::label
        d=diagnostic_t()
        call verify_frontend(source,q,d)
        call expect(d%code/=0,label//': producer attestation rejection')
    end subroutine reject_frontend
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        checks=checks+1
        if(ok)return
        write(error_unit,'(a)')label
        if(allocated(d%message))write(error_unit,'(a)')d%message
        error stop 1
    end subroutine expect
end program test_three_index_forall_guards
