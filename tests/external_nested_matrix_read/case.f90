program witness
  implicit none
  integer :: a(2,3),i,j,v,s,n,m
  a=reshape([-11,-21,-12,-22,-13,-23],[2,3])
  i=-7; j=-8
  open(17,file='test.dat',status='old')
  read(17,*) n,m
  read(17,*,iostat=s) ((a(i,j),j=1,m),i=1,n)
  print '(9i5)',s,i,j,a
  read(17,*,iostat=s) v
  print '(2i5)',s,v
end program
