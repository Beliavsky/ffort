program test_constructor_shape_producer
use fortfront_compiler
use fortfront_ast,only:array_literal_node,call_or_subscript_node,assignment_node,identifier_node
use semantic_array_literal,only:infer_array_literal_type
use type_system_unified,only:mono_type_t,create_mono_type,TARRAY,TINT,TVAR,TREAL
use ast_arena_modern,only:ast_arena_t
implicit none
type(compiler_frontend_options_t)::opts
type(compiler_frontend_result_t)::front
integer::i,root,child,source,j,checks,m,k,key1,key2,actual1,actual2
integer,allocatable::saved_args(:)
type(mono_type_t)::typ,original_type
type(array_literal_node)::constructor
character(*),parameter::nl=new_line('a')
checks=0
opts%input_mode=INPUT_MODE_STANDARD;opts%operating_mode=OPERATING_MODE_STRICT
opts%standardize=.false.;opts%run_semantics=.true.
call compile_frontend_from_string('program p'//nl//'integer::a(2,3)'//nl// &
 'print *,[1,shape(a)]'//nl//'end program',front,opts)
call expect(front%success(),'source compile')
root=0;child=0
 do i=1,front%arena%entry_count
 if(.not.front%arena%has_node_at(i))cycle
 select type(node=>front%arena%entries(i)%node)
 type is(array_literal_node)
  if(.not.allocated(node%element_indices))cycle
  if(size(node%element_indices)/=2)cycle
  root=i;child=node%element_indices(2);constructor=node
 end select
 enddo
call expect(root>0.and.child>0,'constructor found')
select type(node=>front%arena%entries(child)%node)
type is(call_or_subscript_node)
 saved_args=node%arg_indices;source=saved_args(1)
class default
 error stop 'SHAPE call missing'
end select
! Force the original generic SHAPE type's unknown vector extent. The new
! STANDARD item recovery must obtain length from SOURCE rank, not data values.
front%arena%entries(child)%node%inferred_type=create_mono_type(TARRAY,args=[create_mono_type(TINT)],array_size=-1)
typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
call expect(typ%kind==TARRAY.and.typ%size==3,'known SHAPE rank2 length plus scalar')
! Repeated calls cannot consume a global budget or leak a mode setting.
do j=1,6
 typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_LAZY)
 call expect(typ%kind==TARRAY.and.typ%size==2,'LAZY retains exact legacy item-count extent')
 typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
 call expect(typ%kind==TARRAY.and.typ%size==3,'STANDARD repeated extent')
enddo
select type(node=>front%arena%entries(child)%node)
type is(call_or_subscript_node)
 node%is_intrinsic=.false.
 typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
 call expect(typ%size==-1,'user SHAPE not promoted')
 node%is_intrinsic=.true.
 node%is_array_access=.true.
 typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
 call expect(typ%size==-1,'array access not promoted')
 node%is_array_access=.false.
 deallocate(node%arg_indices);allocate(node%arg_indices(0:0));node%arg_indices=source
 typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
 call expect(typ%size==-1,'lower bound zero rejected')
 deallocate(node%arg_indices);allocate(node%arg_indices(1));node%arg_indices=child
 typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
 call expect(typ%size==-1,'direct call cycle rejected')
 node%arg_indices=saved_args
end select
front%arena%entries(source)%node%resolved_type_found=.true.
do k=0,3
 front%arena%entries(source)%node%resolved_rank=k
 typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
 call expect(typ%size==k+1,'SOURCE rank determines length including scalar')
enddo
front%arena%entries(source)%node%resolved_rank=-1
typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
call expect(typ%size==-1,'unknown rank not zero')
front%arena%entries(source)%node%resolved_rank=16
typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
call expect(typ%size==-1,'overwide rank rejected')
front%arena%entries(source)%node%resolved_type_found=.false.
original_type=front%arena%entries(source)%node%inferred_type
front%arena%entries(source)%node%inferred_type=create_mono_type(TVAR)
typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
call expect(typ%size==-1,'unresolved type not scalar')
typ=create_mono_type(TINT)
do j=1,17
 typ=create_mono_type(TARRAY,args=[typ],array_size=-1)
enddo
front%arena%entries(source)%node%inferred_type=typ
typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
call expect(typ%size==-1,'bounded nested type walk')
front%arena%entries(source)%node%inferred_type=original_type
! Malformed result types must not receive the SHAPE length override.
front%arena%entries(child)%node%inferred_type=create_mono_type(TARRAY,args=[create_mono_type(TREAL)],array_size=-1)
typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
call expect(typ%size==-1,'noninteger SHAPE result not promoted')
front%arena%entries(child)%node%inferred_type=create_mono_type(TARRAY, &
 args=[create_mono_type(TARRAY,args=[create_mono_type(TINT)],array_size=2)],array_size=-1)
typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
call expect(typ%size==-1,'ranktwo SHAPE result not promoted')
! Reparse an exact reordered SOURCE/KIND source for each independent corruption.
do m=0,9
 call compile_frontend_from_string('program p'//nl//'integer::a(2,3)'//nl// &
  'print *,[1,shape(kind=4,source=a)]'//nl//'end program',front,opts)
 call expect(front%success(),'keyword source compile')
 do i=1,front%arena%entry_count
  if(.not.front%arena%has_node_at(i))cycle
  select type(node=>front%arena%entries(i)%node)
  type is(array_literal_node)
   if(.not.allocated(node%element_indices))cycle
   if(size(node%element_indices)/=2)cycle
   constructor=node;child=node%element_indices(2)
  end select
 enddo
 select type(node=>front%arena%entries(child)%node)
 type is(call_or_subscript_node)
  key1=node%arg_indices(1);key2=node%arg_indices(2)
 end select
 select type(arg=>front%arena%entries(key1)%node)
 type is(assignment_node)
  actual1=arg%value_index
 end select
 select type(arg=>front%arena%entries(key2)%node)
 type is(assignment_node)
  actual2=arg%value_index
 end select
 select case(m)
 case(1,2)
  select type(arg=>front%arena%entries(key1)%node)
  type is(assignment_node)
   select type(key=>front%arena%entries(arg%target_index)%node)
   type is(identifier_node)
    if(m==1)key%name='source'
    if(m==2)key%name='bogus'
   end select
  end select
 case(3,4,5)
  select type(arg=>front%arena%entries(key1)%node)
  type is(assignment_node)
   if(m==3)arg%is_walrus=.true.
   if(m==4)arg%value_index=front%arena%size+1
   if(m==5)arg%operator='=>'
  end select
 case(6)
  select type(node=>front%arena%entries(child)%node)
  type is(call_or_subscript_node)
   node%arg_indices(2)=actual2
  end select
 case(7)
  front%arena%entries(actual1)%node%resolved_type_found=.true.
  front%arena%entries(actual1)%node%resolved_rank=1
 case(8)
  front%arena%entries(actual2)%node%resolved_type_found=.true.
  front%arena%entries(actual2)%node%resolved_type_kind=0
 case(9)
  select type(arg=>front%arena%entries(key2)%node)
  type is(assignment_node)
   arg%value_index=child
  end select
 end select
 front%arena%entries(child)%node%inferred_type=create_mono_type(TARRAY,args=[create_mono_type(TINT)],array_size=-1)
 typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
 if(m==0)then
  call expect(typ%size==3,'reordered SOURCE KIND accepted')
 else
  call expect(typ%size==-1,'malformed SHAPE association/type not promoted')
 endif
enddo
! Restore valid SOURCE then reuse one SHAPE node many times: work is linear
! in direct items, not recursively expanded through a shared expression graph.
call compile_frontend_from_string('program p'//nl//'integer::a(2,3)'//nl// &
 'print *,[1,shape(a)]'//nl//'end program',front,opts)
call expect(front%success(),'shared item baseline')
do i=1,front%arena%entry_count
 if(.not.front%arena%has_node_at(i))cycle
 select type(node=>front%arena%entries(i)%node)
 type is(array_literal_node)
  if(.not.allocated(node%element_indices))cycle
  if(size(node%element_indices)/=2)cycle
  constructor=node;child=node%element_indices(2);source=node%element_indices(1)
 end select
enddo
front%arena%entries(child)%node%inferred_type=create_mono_type(TARRAY,args=[create_mono_type(TINT)],array_size=-1)
front%arena%entries(source)%node%inferred_type=create_mono_type(TARRAY,args=[create_mono_type(TINT)],array_size=huge(1))
typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
call expect(typ%size==-1,'constructor extent checked addition')
deallocate(constructor%element_indices);allocate(constructor%element_indices(1024));constructor%element_indices=child
typ=infer_array_literal_type(front%arena,constructor,lookup,INPUT_MODE_STANDARD)
call expect(typ%size==2048,'shared item direct linear sum')
print *,'constructor SHAPE producer checks:',checks
contains
function lookup(arena,index) result(t)
 type(ast_arena_t),intent(inout)::arena
 integer,intent(in)::index
 type(mono_type_t)::t
 t%kind=0
 if(arena%has_node_at(index))t=arena%entries(index)%node%inferred_type
end function
subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
 print *,label
 error stop 1
 endif
end subroutine
end program
