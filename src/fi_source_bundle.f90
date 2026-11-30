! SPDX-License-Identifier: MIT
module fi_source_bundle
    use, intrinsic::iso_fortran_env,only:int64
    use fi_ir,only:diagnostic_t,fail
    use fi_fixed_form,only:is_fixed_filename,normalize_fixed_source
    use fi_limits,only:max_source_bytes,max_combined_source_bytes
    use fi_parser,only:validate_source_lexically
    implicit none
    private
    integer,parameter,public::max_source_files=64
    type::source_file_t
        character(:),allocatable::path,text
        integer::first_line=1,eof_line=1
    end type
    type,public::source_bundle_t
        type(source_file_t)::files(max_source_files)
        integer::count=0,starts(max_source_files)=0
        logical::ready=.false.,any_fixed=.false.
    end type
    public::load_source_bundle,map_source_diagnostic
contains
    subroutine load_source_bundle(paths,lengths,bundle,source,filename,diag,source_form)
        character(*),intent(in)::paths(:)
        integer,intent(in)::lengths(:)
        type(source_bundle_t),intent(out)::bundle
        character(:),allocatable,intent(out)::source
        character(:),allocatable,intent(inout)::filename
        type(diagnostic_t),intent(inout)::diag
        integer,intent(in),optional::source_form
        character(:),allocatable::normalized
        integer::k,j,unit,ios,total,raw_total,at,line,n,form,combined_cap
        integer(int64)::bytes
        logical::exists,fixed
        character(32)::limit,combined_limit
        if(diag%code/=0)return
        n=size(paths)
        if(n<1.or.n>max_source_files.or.size(lengths)/=n)then
            call fail(diag,'Invalid source file count (maximum 64)');return
        end if
        total=0;raw_total=0;line=1;form=0
        if(present(source_form))form=source_form
        if(form<0.or.form>2)then
            call fail(diag,'Invalid source form selector');return
        end if
        combined_cap=merge(max_combined_source_bytes,max_source_bytes,n>1)
        write(limit,'(i0)')max_source_bytes
        write(combined_limit,'(i0)')combined_cap
        do k=1,n
            if(lengths(k)<1.or.lengths(k)>len(paths(k)))then
                call fail(diag,'Invalid source filename length');return
            end if
            filename=paths(k)(:lengths(k))
            bundle%files(k)%path=filename
            inquire(file=filename,exist=exists,size=bytes,iostat=ios)
            if(ios/=0.or..not.exists)then
                call fail(diag,'Cannot read source file: '//filename);return
            end if
            if(bytes<0)then
                call fail(diag,'Cannot determine source file size: '//filename);return
            end if
            if(bytes>int(max_source_bytes,int64))then
                call fail(diag,'Source file exceeds '//trim(limit)//'-byte limit');return
            end if
            if(k>1)then
                total=total+1;raw_total=raw_total+1
            end if
            if(bytes>int(combined_cap-raw_total,int64))then
                call fail(diag,'Combined source exceeds '//trim(combined_limit)//'-byte limit (including file separators)');return
            end if
            allocate(character(int(bytes))::bundle%files(k)%text,stat=ios)
            if(ios/=0)then
                call fail(diag,'Cannot allocate source buffer');return
            end if
            open(newunit=unit,file=filename,status='old',action='read',access='stream',form='unformatted',iostat=ios)
            if(ios/=0)then
                call fail(diag,'Cannot open source file: '//filename);return
            end if
            if(bytes>0)read(unit,iostat=ios)bundle%files(k)%text
            close(unit)
            if(ios/=0)then
                call fail(diag,'Cannot read complete source file: '//filename);return
            end if
            raw_total=raw_total+int(bytes)
            fixed=is_fixed_filename(filename)
            if(form/=0)fixed=form==1
            if(fixed)then
                call normalize_fixed_source(bundle%files(k)%text,normalized,diag)
                if(diag%code/=0)return
                call move_alloc(normalized,bundle%files(k)%text)
                bundle%any_fixed=.true.
            end if
            bytes=len(bundle%files(k)%text)
            if(bytes>int(combined_cap-total,int64))then
                call fail(diag,'Combined normalized source exceeds '//trim(combined_limit)//'-byte limit (including file separators)');return
            end if
            if(n>1.or.fixed)call validate_source_lexically(bundle%files(k)%text,diag)
            if(diag%code/=0)return
            bundle%starts(k)=line;bundle%files(k)%first_line=line
            bundle%files(k)%eof_line=1
            do j=1,int(bytes)
                if(bundle%files(k)%text(j:j)==achar(10))then
                    line=line+1;bundle%files(k)%eof_line=bundle%files(k)%eof_line+1
                end if
            end do
            total=total+int(bytes)
            if(k<n)line=line+1
        end do
        allocate(character(total)::source,stat=ios)
        if(ios/=0)then
            call fail(diag,'Cannot allocate combined source buffer');return
        end if
        at=1
        do k=1,n
            j=len(bundle%files(k)%text)
            source(at:at+j-1)=bundle%files(k)%text;at=at+j
            if(k<n)then
                source(at:at)=achar(10);at=at+1
            end if
            deallocate(bundle%files(k)%text)
        end do
        bundle%count=n;bundle%ready=.true.
    end subroutine
    subroutine map_source_diagnostic(bundle,diag,filename)
        type(source_bundle_t),intent(in)::bundle
        type(diagnostic_t),intent(inout)::diag
        character(:),allocatable,intent(inout)::filename
        integer::k
        if(.not.bundle%ready)return
        if(diag%line<=0)then
            if(bundle%count>1)filename='<sources>'
            return
        end if
        k=bundle%count
        do while(k>1)
            if(diag%line>=bundle%starts(k))exit
            k=k-1
        end do
        filename=bundle%files(k)%path
        diag%line=min(bundle%files(k)%eof_line,max(1,diag%line-bundle%starts(k)+1))
    end subroutine
end module
