PROGRAM test_unpack
    IMPLICIT NONE
    logical :: mask(2,3), mask3(2,1,2)
    integer :: v(4), field(2,3), field_bad(3,2), u(2,3), u3(2,1,2)
    real(kind=8) :: r(3)
    complex :: z(3)
    character(:), allocatable :: text(:)

    v = [4,8,12,99]
    mask = reshape([.true.,.false.,.true.,.false.,.false.,.true.],[2,3])
    field = reshape([11,12,13,14,15,16],[2,3])
    field_bad = 10
    u = unpack(mask=mask, field=field, vector=v)
    print '(6i5)', u
    mask3 = reshape([.true.,.false.,.false.,.true.],[2,1,2])
    u3 = unpack([5,9],mask3,-1)
    print '(4i5)', u3
    print '(2i5)', shape(unpack(v,mask(1:0,:),7))
    r = unpack([1.0_8,2.0_8],[.false.,.true.,.true.], 3.0_8)
    print '(3f5.1)', r
    print '(3a2)', unpack(['xy','ab'],[.true.,.false.,.true.],'--')
    print '(2l2)', unpack([.false.],[.false.,.true.],.true.)
    z = unpack([(1.0,-2.0)],[.false.,.true.,.false.],(3.0,4.0))
    print '(3f5.1)', aimag(z)
    allocate(character(2) :: text(1))
    text(1) = 'ok'
    print '(2a2)', unpack(text,[.true.,.false.],'??')
    print '(i5)', len(unpack(text,[.false.],'--'))
    deallocate(text)
end program test_unpack
