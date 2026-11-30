! SPDX-License-Identifier: MIT
program test_internal_record_pair_read_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module date_pair_reference'//nl// &
        '  implicit none'//nl// &
        '  type :: day_cell'//nl// &
        '    integer :: month=0, day=0, year=2000'//nl// &
        '  end type'//nl// &
        'contains'//nl// &
        '  subroutine read_pair(which,left,right,stat_class)'//nl// &
        '    integer,intent(in) :: which'//nl// &
        '    type(day_cell),intent(out) :: left,right'//nl// &
        '    integer,intent(out) :: stat_class'//nl// &
        '    character(60) :: row_text'//nl// &
        '    integer :: ios'//nl// &
        '    if(which==1)then'//nl// &
        '      row_text=''11,29,2024,2,14,2025'''//nl// &
        '    else if(which==2)then'//nl// &
        '      row_text=''6,,2042,2*,1901'''//nl// &
        '    else if(which==3)then'//nl// &
        '      row_text=''1,2 /'''//nl// &
        '    else if(which==4)then'//nl// &
        '      row_text=''5,10,2044,7'''//nl// &
        '    else'//nl// &
        '      row_text=''4,8,1960,3,broken,2005'''//nl// &
        '    end if'//nl// &
        '    read(row_text,*,iostat=ios) left,right'//nl// &
        '    stat_class=0'//nl// &
        '    if(ios<0)stat_class=-1'//nl// &
        '    if(ios>0)stat_class=1'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program verify_read_pair'//nl// &
        '  use date_pair_reference'//nl// &
        '  implicit none'//nl// &
        '  type(day_cell) :: a,b'//nl// &
        '  integer :: i, event_status'//nl// &
        '  do i=1,5'//nl// &
        '    a%month=66'//nl// &
        '    a%day=67'//nl// &
        '    a%year=6666'//nl// &
        '    b%month=77'//nl// &
        '    b%day=78'//nl// &
        '    b%year=7777'//nl// &
        '    call read_pair(i,a,b,event_status)'//nl// &
        '    if(event_status==0)then'//nl// &
        '      write(*,''(7(i0,1x))'') event_status,a%month,a%day,a%year,b%month,b%day,b%year'//nl// &
        '    else'//nl// &
        '      write(*,''(i0)'') event_status'//nl// &
        '    end if'//nl// &
        '  end do'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,i,r,owner,checks
    checks=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    do pc=1,good%nc
        if(valid_internal_record_pair_read(good,good%code(pc)))exit
    end do
    call expect(pc<=good%nc)
    r=good%code(pc)%items(1)
    owner=good%expressions(r)%symbol
    bad=good
    bad%code(pc)%items(2)=r
    call refuse()
    bad=good
    bad%symbols(owner)%dummy_intent=1
    call refuse()
    bad=good
    bad%code(pc)%b=0
    call refuse()
    bad=good
    bad%expressions(r)%parenthesized=.true.
    call refuse()
    bad=good
    i=bad%code(pc)%items(2)
    bad%code(pc)%items=[i,r]
    call expect(valid_internal_record_pair_read(bad,bad%code(pc)))
    call verify_frontend(source,bad,d)
    call expect(d%code/=0)
    write(*,'(a,i0)') 'PASS paired internal READ guards: ',checks
contains
    subroutine expect(ok)
        logical,intent(in)::ok
        if(.not.ok)then
            write(*,'(a,i0)') 'Failed paired internal READ guard: ',checks+1
            error stop 1
        end if
        checks=checks+1
    end subroutine
    subroutine refuse()
        call expect(.not.valid_internal_record_pair_read(bad,bad%code(pc)))
        call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end subroutine
end program
