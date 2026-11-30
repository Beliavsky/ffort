module series_base
  implicit none
  private
  public :: num_obs, series
  type :: series
    integer :: key=7
  end type
  interface num_obs
    module procedure int_obs
  end interface
contains
  elemental integer function int_obs(n) result(m)
    type(series), intent(in) :: n
    m=n%key+100
  end function
end module
module frame_base
  use series_base, only: num_obs
  implicit none
  private
  public :: stamp, frame, num_obs, num_var
  type :: stamp
    integer :: day=1, month=2, year=2030
  end type
  type :: frame
    character(1000) :: title=''
    type(stamp), allocatable :: dates(:)
    character(20), allocatable :: sym(:)
    real(8), allocatable :: xx(:,:)
    logical, allocatable :: good(:,:)
    character(100), allocatable :: names(:)
  end type
  interface num_obs
    module procedure frame_obs
  end interface
  interface num_var
    module procedure frame_var
  end interface
contains
  elemental integer function frame_obs(df) result(n)
    type(frame), intent(in) :: df
    if (allocated(df%xx)) then
      n=size(df%xx,1)
    else
      n=-1
    end if
  end function
  elemental integer function frame_var(df) result(n)
    type(frame), intent(in) :: df
    if (allocated(df%xx)) then
      n=size(df%xx,2)
    else
      n=-1
    end if
  end function
end module
module consumer
  use frame_base, only: frame,num_obs,num_var
  use series_base, only: series
  implicit none
  private
  public :: measure_all, vector_function
contains
  subroutine measure_all(boxes)
    type(frame), intent(in) :: boxes(:)
    integer :: ix
    type(series) :: jj
    do ix=1,size(boxes)
      call measure(boxes(ix))
    end do
    write(*,'(i0)') num_obs(jj)
  end subroutine
  subroutine measure(df)
    type(frame), intent(in) :: df
    real(8) :: scratch(2:num_obs(df),num_var(df))
    integer :: ix,jx
    do jx=1,size(scratch,2)
      do ix=lbound(scratch,1),ubound(scratch,1)
        scratch(ix,jx)=real(ix+10*jx,8)
      end do
    end do
    write(*,'(i0,1x,i0,1x,i0)') size(scratch,1),size(scratch,2),int(sum(scratch))
  end subroutine
  function vector_function(df) result(xvec)
    type(frame), intent(in) :: df
    real(8) :: xvec(num_var(df),num_var(df))
    xvec=2.0_8
  end function
end module
program probe
  use frame_base, only: frame
  use consumer, only: measure_all
  implicit none
  type(frame), allocatable :: boxes(:)
  type(frame) :: seed
  allocate(boxes(4))
  allocate(seed%xx(-2:1,9:10))
  seed%xx=0.0_8
  boxes(1)=seed
  deallocate(seed%xx)
  allocate(seed%xx(-2:-3,9:10))
  boxes(2)=seed
  deallocate(seed%xx)
  boxes(3)=seed
  allocate(seed%xx(-2:0,9:8))
  boxes(4)=seed
  call measure_all(boxes)
end program
