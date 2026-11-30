program independent_producer_modes
use fortfront_compiler
use type_system_unified,only:mono_type_t
use fortfront_ast,only:array_literal_node
implicit none
type(compiler_frontend_options_t)::opts
type(compiler_frontend_result_t)::front
type(resolved_type_query_t)::typ
integer::mode,i,j,child,found,checks,rawrank
type(mono_type_t)::raw
logical::nested
character(*),parameter::nl=new_line('a')
checks=0
! Repeat modes in alternating order to expose process-global mode leakage.
do mode=1,6
 opts%input_mode=INPUT_MODE_STANDARD
 if(mod(mode,2)==0)opts%input_mode=INPUT_MODE_LAZY
 opts%operating_mode=OPERATING_MODE_STRICT
 opts%standardize=.false.
 opts%run_semantics=.true.
 call compile_frontend_from_string('program p'//nl//'implicit none'//nl// &
  'print *,[[1,2],[3,4]]'//nl//'end program',front,opts)
 if(.not.front%success())then
  if(allocated(front%error_msg))print *,front%error_msg
  error stop 'producer mode compile failed'
 end if
 found=0
 do i=1,front%arena%entry_count
  if(.not.front%arena%has_node_at(i))cycle
  select type(node=>front%arena%entries(i)%node)
  type is(array_literal_node)
   if(.not.allocated(node%element_indices))cycle
   if(size(node%element_indices)/=2)cycle
   nested=.true.
   do j=1,2
    child=node%element_indices(j)
    if(.not.front%arena%has_node_at(child))then
     nested=.false.;exit
    end if
    select type(item=>front%arena%entries(child)%node)
    type is(array_literal_node)
    class default
     nested=.false.
    end select
   end do
   if(.not.nested)cycle
   found=found+1;typ=query_resolved_type(front%arena,i)
   if(.not.typ%found.or.typ%type_kind/=TINT.or.typ%kind_value/=4) error stop 'producer scalar element type mismatch'
   raw=node%inferred_type;rawrank=0
   do while(raw%kind==TARRAY.and.rawrank<10)
    rawrank=rawrank+1
    if(.not.raw%has_args())exit
    raw=raw%get_arg(1)
   end do
   print *,mode,typ%rank,rawrank
   if(mod(mode,2)==1.and.rawrank/=1)error stop 'STANDARD constructor not rankone'
   if(mod(mode,2)==0.and.rawrank/=2)error stop 'LAZY nested-array behavior changed'
  end select
 end do
 if(found/=1)error stop 'outer constructor missing or ambiguous'
 checks=checks+1
end do
print *, 'PASS independent alternating STANDARD/LAZY modes:',checks
end program
