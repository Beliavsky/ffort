! SPDX-License-Identifier: MIT
program test_stdout_format_label_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module display_mod'//nl//'contains'//nl// &
        'subroutine child()'//nl//'write(*,10) 12'//nl//"10 format('child=',i0)"//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl// &
        'use display_mod, only: child'//nl//'implicit none'//nl//'call child()'//nl// &
        'if (.false.) then'//nl//"0010 FORMAT('main=', &"//nl//'i0)'//nl//'end if'//nl// &
        'write(*,fmt=00010) 15'//nl//'write(*,20) 17'//nl//"20 format('other=',i0)"//nl//'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,j,main_write,local_alternate,child_write
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'independent parser accepts source labels')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'adapter independently accepts source labels')
    main_write=0;local_alternate=0;child_write=0
    do j=1,p%nc
       if(p%code(j)%op/=op_print.or..not.allocated(p%code(j)%format))cycle
       select case(p%code(j)%format)
       case("('main=',i0)"); main_write=j
       case("('other=',i0)"); local_alternate=j
       case("('child=',i0)"); child_write=j
       end select
    end do
    call expect(min(main_write,local_alternate,child_write)>0,'distinct resolved literal formats')
    call expect(all(p%code(:p%nc)%statement_label==0),'FORMAT never becomes an executable label')
    do trial=1,7
       bad=p
       select case(trial)
       case(1)
          bad%code(main_write)%format=p%code(child_write)%format
       case(2)
          bad%code(main_write)%format=p%code(local_alternate)%format
       case(3)
          bad%code(main_write)%format="('MAIN=',i0)"
       case(4)
          bad%code(main_write)%column=bad%code(main_write)%column+1
       case(5)
          bad%code(main_write)%statement_label=10
       case(6)
          deallocate(bad%code(main_write)%format)
       case(7)
          bad%code(main_write)%advance_mode=1
       end select
       d=diagnostic_t()
       call verify_frontend(source,bad,d)
       call expect(d%code/=0,'producer rejects forged FORMAT binding, controls, bytes or occurrence')
    end do
    print '(a)','PASS: seven stdout FORMAT label source mutations'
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
