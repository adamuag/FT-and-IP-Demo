function data = readNPY(file)
    fid = fopen(file,'r','l');
    if fid < 0, error('Cannot open %s.',file); end
    cleanup = onCleanup(@() fclose(fid));
    magic = fread(fid,6,'uint8')';
    if ~isequal(magic,[147 double('NUMPY')])
        error('Invalid NPY magic header.');
    end
    version = fread(fid,2,'uint8');
    switch version(1)
        case 1
            headerLength = fread(fid,1,'uint16');
        case {2,3}
            headerLength = fread(fid,1,'uint32');
        otherwise
            error('Unsupported NPY major version %d.',version(1));
    end
    header = char(fread(fid,headerLength,'uint8')');
    descr = regexp(header,'''descr''\s*:\s*''([^'']+)''','tokens','once');
    shape = regexp(header,'''shape''\s*:\s*\(([^)]*)\)','tokens','once');
    if isempty(descr) || isempty(shape)
        error('Could not parse NPY header.');
    end
    descr = descr{1};
    dims = str2double(strsplit(shape{1},','));
    dims = dims(~isnan(dims));
    fortranOrder = ~isempty(regexp(header,'''fortran_order''\s*:\s*True','once'));
    machine = 'l';
    if descr(1) == '>', machine = 'b'; end
    codes = {'f8','f4','i8','i4','i2','i1','u8','u4','u2','u1','b1'};
    precisions = {'double','single','int64','int32','int16','int8','uint64','uint32','uint16','uint8','uint8'};
    [known,index] = ismember(descr(2:end),codes);
    if ~known, error('Unsupported NPY dtype: %s',descr); end
    raw = fread(fid,prod(dims),['*' precisions{index}],0,machine);
    if numel(raw) ~= prod(dims), error('NPY file is truncated.'); end
    if strcmp(descr(2:end),'b1'), raw = logical(raw); end
    if numel(dims) < 2
        data = raw;
    elseif fortranOrder
        data = reshape(raw,dims);
    else
        data = permute(reshape(raw,fliplr(dims)),numel(dims):-1:1);
    end
end
