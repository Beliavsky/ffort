! SPDX-License-Identifier: MIT
program test_do_goto_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='program p'//nl//'implicit none'//nl//'integer :: i,j,k'//nl// &
        'k=0'//nl//'if(k==0)then'//nl//'do i=1,2'//nl//'do j=1,3'//nl// &
        'if(j==2) goto 30'//nl//'k=k+1'//nl//'end do'//nl//'30 continue'//nl// &
        'k=k+2'//nl//'end do'//nl//'end if'//nl//'print *,k'//nl//'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer,allocatable :: parents(:)
    integer :: trial,outer,inner,edge,dest,j
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'independent parser accepts fixture')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer independently agrees')
    outer=0;inner=0;edge=0;dest=0
    do j=1,p%nc
        if(p%code(j)%op==op_do)then
            if(outer==0)then
                outer=j
            else
                inner=j
            end if
        end if
        if(p%code(j)%op==op_goto)edge=j
        if(p%code(j)%goto_label)dest=j
    end do
    call expect(min(outer,inner,edge,dest)>0,'two DOs, source and target')
    call expect(valid_goto_metadata(p,parents),'verified active-map proof')
    call expect(allocated(parents),'source uses active DO loops')
    call expect(parents(edge)==inner.and.parents(inner)==outer.and.parents(dest)==outer,'strict same outer DO only')
    do trial=1,6
        bad=p
        select case(trial)
        case(1)
            bad%code(edge)%column=bad%code(edge)%column+1
        case(2)
            bad%code(dest)%column=bad%code(dest)%column+1
        case(3)
            bad%code(edge)%a=31
            bad%code(dest)%statement_label=31
        case(4)
            bad%code(outer)%line=bad%code(outer)%line+1
        case(5)
            bad%code(dest)%op=op_assign
        case(6)
            bad%code(inner)%target=bad%code(outer)%target
        end select
        if(trial==3)call expect(valid_goto_metadata(bad),'altered numeric label still agrees internally')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged active ancestry, source target or label')
    end do
    print '(a)','PASS: six active DO GO TO source and ancestry mutations'
contains
    subroutine expect(ok,reason)
        logical,intent(in) :: ok
        character(*),intent(in) :: reason
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine expect
end program
