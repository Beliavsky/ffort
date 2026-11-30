module row_printer
contains
    subroutine format_row(v, result_text)
        implicit none
        real(kind=8), intent(in) :: v(:)
        character(len=24), intent(out) :: result_text
        character(len=24) :: row
        integer :: lo, hi
        row = '01234567...........XYZ89'
        lo = 9
        hi = 19
        write (row(lo:hi), '(f4.1,1x,f4.1)') v(2:3)
        result_text = row
    end subroutine
end module

program example
    use row_printer, only: format_row
    implicit none
    character(len=24) :: report
    character(len=6) :: direct
    real(kind=8) :: x(3)
    x = [1d0, 2d0, 3d0]
    call format_row(x, report)
    print '(a)', '|'//report//'|'
    write (direct(:), '(a)') 'xy'
    print '(a)', '|'//direct//'|'
    write (direct(3:), '(a)') 'a'
    print '(a)', '|'//direct//'|'
end program
