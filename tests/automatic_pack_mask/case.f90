module rec_pack
    implicit none
    type :: item_record
        integer :: key=0
    end type
contains
    pure subroutine copy_entries(input,output)
        type(item_record),intent(in) :: input(:)
        type(item_record),allocatable,intent(out) :: output(:)
        allocate(output(size(input)))
        output=input
    end subroutine
    subroutine select_entries(input,output)
        type(item_record),intent(in) :: input(:)
        type(item_record),allocatable,intent(out) :: output(:)
        logical :: mask(size(input))
        integer :: i
        mask=.false.
        do i=1,size(input)
             mask(i)=input(i)%key>0
        end do
        call copy_entries(pack(input,mask),output)
    end subroutine
end module
program verify
    use rec_pack, only: item_record,select_entries
    implicit none
    type(item_record),allocatable :: values(:),result(:),empty(:)
    allocate(values(4),empty(0))
    values(1)%key=3
    values(2)%key=-4
    values(3)%key=7
    values(4)%key=2
    call select_entries(values,result)
    print '(4i5)',size(result),result(1)%key,result(2)%key,result(3)%key
    call select_entries(empty,result)
    print '(i5)',size(result)
end program
