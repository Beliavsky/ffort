module date_records
    implicit none
    type :: day_record
        integer :: month=0,day=0,year=0
    end type
contains
    subroutine write_vector(records, label, out)
        type(day_record), intent(in) :: records(:)
        character(*), intent(in) :: label
        integer, intent(in), optional :: out
        character(100) :: local_label
        integer :: unit
        local_label=label
        unit=6
        if (present(out)) unit=out
        write(unit,"(a,':',1x,'n=',i0,100(1x,2(i2.2,'/'),i4.4))") trim(local_label),size(records),records
    end subroutine
end module

program verify
    use date_records, only: day_record,write_vector
    implicit none
    type(day_record), allocatable :: small(:),empty(:),large(:)
    integer :: i
    allocate(small(2),empty(0),large(101))
    do i=1,101
        large(i)%month=mod(i,12)+1
        large(i)%day=mod(i,28)+1
        large(i)%year=1900+i
    end do
    do i=1,2
        small(i)%month=mod(i,12)+1
        small(i)%day=mod(i,28)+1
        small(i)%year=1900+i
    end do
    call write_vector(small,'two')
    call write_vector(empty,'empty')
    call write_vector(large,'all')
end program
