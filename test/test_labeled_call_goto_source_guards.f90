! SPDX-License-Identifier: MIT
program test_labeled_call_goto_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module transfers'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine add(x)'//nl//'integer,intent(inout)::x'//nl//'x=x+1'//nl//'end subroutine'//nl// &
        'subroutine sub(x)'//nl//'integer,intent(inout)::x'//nl//'x=x-1'//nl//'end subroutine'//nl// &
        'end module'//nl//'program demo'//nl//'use transfers,only:add,sub'//nl//'implicit none'//nl// &
        'integer::v,other'//nl//'v=0'//nl//'other=11'//nl//'goto 00020'//nl// &
        'call sub(other)'//nl//'20 call add(v)'//nl//'if(v<2) go to 20'//nl//'print *,v,other'//nl//'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,pc,branch,plain,alternate,wrong_sym,actual,j
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'independent parser accepts fixture')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer independently agrees')
    pc=0;branch=0;plain=0;alternate=0;wrong_sym=0
    do j=1,p%nc
        if(p%code(j)%op==op_call)then
            if(p%code(j)%goto_label)then
                pc=j
            else
                plain=j
            end if
        end if
        if(p%code(j)%op==op_goto)branch=j
    end do
    do j=1,p%ns
        if(trim(p%symbols(j)%name)=='other')wrong_sym=j
    end do
    call expect(min(pc,branch,plain,wrong_sym)>0,'both CALLs and one independent branch plus other compatible binding')
    actual=p%code(pc)%items(1)
    alternate=p%code(plain)%symbol
    call expect(valid_goto_labeled_call(p,p%code(pc)),'structure of labeled direct CALL')
    do trial=1,7
        bad=p
        select case(trial)
        case(1)
            bad%code(pc)%column=bad%code(pc)%column+1
        case(2)
            bad%code(pc)%symbol=alternate
        case(3)
            bad%expressions(actual)%symbol=wrong_sym
        case(4)
            bad%code(branch)%target=plain
        case(5)
            bad%code(pc)%statement_label=21
        case(6)
            bad%code(pc)%goto_label=.false.
        case(7)
            bad%code(pc)%lexical_block=1
        end select
        if(trial==2)call expect(valid_goto_labeled_call(bad,bad%code(pc)),'alternate callee structurally valid')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged labeled CALL or branch')
    end do
    print '(a)','PASS: seven labeled CALL source, call binding and GO TO guard mutations'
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
