! SPDX-License-Identifier: MIT
program test_writable_component_element_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = &
        'module m'//nl//'implicit none'//nl//'type :: rec'//nl// &
        'real(8), allocatable :: cells(:)'//nl//'end type'//nl//'contains'//nl// &
        'subroutine update(first, second)'//nl//'real(8), intent(out) :: first'//nl// &
        'real(8), intent(inout) :: second'//nl//'first=3.0_8'//nl//'second=second+4.0_8'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'type(rec) :: row'//nl//'allocate(row%cells(0:2))'//nl// &
        'row%cells(0)=-8.0_8'//nl//'row%cells(1)=8.0_8'//nl// &
        'row%cells(2)=-1.0_8'//nl//'call update(row%cells(0),row%cells(1))'//nl// &
        'if (row%cells(0)/=3.0_8.or.row%cells(1)/=12.0_8.or.row%cells(2)/=-1.0_8) error stop 1'//nl//'end program'
    type(program_t) :: p, bad
    type(diagnostic_t) :: d
    integer :: trial,j,pc,a,b,owner,sub,proc,fd
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'baseline parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'baseline adapter')
    call execute_program(p,d,max_steps=10000_int64)
    call expect(d%code==0,'baseline copy-out to disjoint same-field elements')
    pc=0
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
    end do
    call expect(pc>0,'find writable component CALL')
    a=p%code(pc)%items(1);b=p%code(pc)%items(2)
    sub=p%expressions(a)%right
    owner=p%expressions(p%expressions(p%expressions(a)%left)%left)%symbol
    proc=p%code(pc)%symbol
    fd=p%procedures(proc)%args(1)
    do trial=1,11
        bad=p
        select case(trial)
        case(1); bad%expressions(a)%parenthesized=.true.
        case(2); bad%symbols(owner)%is_target=.true.
        case(3); bad%symbols(owner)%is_saved=.true.
        case(4); bad%symbols(fd)%is_optional=.true.
        case(5); bad%symbols(fd)%is_pointer=.true.
        case(6); bad%expressions(a)%right=a
        case(7); bad%expressions(sub)%value%tag=ty_real
        case(8); bad%expressions(a)%third=sub
        case(9); bad%code(pc)%items(2)=a
        case(10); bad%expressions(b)%right=sub
        case(11); bad%expressions(a)%column=bad%expressions(a)%column+1
        end select
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects forged metadata or source occurrence')
        if(trial==11)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects forged metadata or overlapping component offsets')
        if(trial==9.or.trial==10)then
            call expect(allocated(d%message),'overlap diagnostic exists')
            call expect(index(d%message,'alias')>0.or.index(d%message,'overlap')>0,'runtime detects overlap before copy-out')
        end if
    end do
    print '(a)', 'PASS: writable element baseline plus 11 adapter and 10 runtime rejection checks'
contains
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        if(ok)return
        print *, trial,label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
