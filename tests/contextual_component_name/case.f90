module structures
    implicit none
    type :: description
        integer :: n=0, len=0
    end type
contains
    subroutine initialize(x,text)
        type(description), intent(inout) :: x
        character(*), intent(in) :: text
        x%len=len(text)
        x%n=2
    end subroutine
end module
program verify
    use structures, only: description, initialize
    implicit none
    type(description) :: x
    call initialize(x,'abcdef')
    write(*,'(3i5)') x%n,x%len,len('xyz')
    x%LEN=x%len+1
    write(*,'(i5)') x%len
end program
