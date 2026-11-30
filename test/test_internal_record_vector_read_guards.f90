! SPDX-License-Identifier: MIT
program test_internal_record_vector_read_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module scalar_vector_read_check'//nl// &
        '  implicit none'//nl// &
        '  type :: stamp'//nl// &
        '    integer :: label=-55'//nl// &
        '    real(8) :: value=-7.25_8'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  subroutine read_stamp_set(mode,labels,reported)'//nl// &
        '    integer,intent(in) :: mode'//nl// &
        '    type(stamp),allocatable,intent(out) :: labels(:)'//nl// &
        '    integer,intent(out) :: reported'//nl// &
        '    character(72) :: line_text'//nl// &
        '    integer :: n'//nl// &
        '    n=-900'//nl// &
        '    if(mode==1)then'//nl// &
        '      allocate(labels(-6:-4))'//nl// &
        '      line_text=''99,2,8.5,4,1.25,6,16.0'''//nl// &
        '    else if(mode==2)then'//nl// &
        '      allocate(labels(-6:-4))'//nl// &
        '      line_text='',7,,2*,9,0.5'''//nl// &
        '    else if(mode==3)then'//nl// &
        '      allocate(labels(-6:-4))'//nl// &
        '      line_text=''8,3,2.25 /'''//nl// &
        '    else if(mode==4)then'//nl// &
        '      allocate(labels(0))'//nl// &
        '      line_text=''-22'''//nl// &
        '    else'//nl// &
        '      allocate(labels(-6:-4))'//nl// &
        '      line_text=''8,3,2.25'''//nl// &
        '    end if'//nl// &
        '    read(line_text,*) n,labels'//nl// &
        '    reported=n'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program observe'//nl// &
        '  use scalar_vector_read_check'//nl// &
        '  implicit none'//nl// &
        '  type(stamp),allocatable :: labels(:)'//nl// &
        '  integer :: n,i,k'//nl// &
        '  do k=1,4'//nl// &
        '    call read_stamp_set(k,labels,n)'//nl// &
        '    write(*,''(3(i0,1x))'') n,lbound(labels,1),size(labels)'//nl// &
        '    do i=lbound(labels,1),ubound(labels,1)'//nl// &
        '      write(*,''(2(i0,1x))'') labels(i)%label,int(4*labels(i)%value)'//nl// &
        '    end do'//nl// &
        '  end do'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,r,owner,i,checks
    checks=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    do pc=1,good%nc
        if(valid_internal_record_vector_read(good,good%code(pc)))exit
    end do
    call expect(pc<=good%nc)
    r=good%code(pc)%items(2)
    owner=good%expressions(r)%symbol
    i=good%code(pc)%items(1)
    bad=good
    bad%code(pc)%items=[r,i]
    call reject()
    bad=good
    bad%symbols(owner)%dummy_intent=1
    call reject()
    bad=good
    bad%symbols(owner)%is_target=.true.
    call reject()
    bad=good
    bad%code(pc)%b=i
    call reject()
    bad=good
    bad%expressions(r)%parenthesized=.true.
    call reject()
    bad=good
    bad%expressions(r)%column=bad%expressions(r)%column+1
    call expect(valid_internal_record_vector_read(bad,bad%code(pc)))
    call verify_frontend(source,bad,d)
    call expect(d%code/=0)
    write(*,'(a,i0)') 'PASS flat vector internal READ guards: ',checks
contains
    subroutine expect(ok)
        logical,intent(in)::ok
        if(.not.ok)then
            write(*,'(a,i0)') 'Failed flat vector internal READ guard: ',checks+1
            error stop 1
        end if
        checks=checks+1
    end subroutine
    subroutine reject()
        call expect(.not.valid_internal_record_vector_read(bad,bad%code(pc)))
        call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end subroutine
end program
