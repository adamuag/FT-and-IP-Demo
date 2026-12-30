function data = readNPY(file)
    fid = fopen(file,'rb','l');
    cleanup = onCleanup(@() fclose(fid));
    magic = fread(fid,6,'uint8=>char')';
    if ~isequal(uint8(magic(1:5)),uint8([147 78 85 77 89])) || ~ismember(magic(6),[char(1),char(2)])
        error('Invalid NPY magic header.');
    end
    major = uint8(magic(6));
    fread(fid,1,'uint8=>uint8');
    if major == 1
        headerLength = fread(fid,1,'uint16=>uint16');
    elseif major == 2
        headerLength = fread(fid,1,'uint32=>uint32');
    else
        error('Unsupported NPY major version %d.',major);
    end
    headerBytes = fread(fid,headerLength,'uint8=>char')';
    descrToken = regexp(headerBytes,'''descr''\s*:\s*''([^'']+)''','tokens','once');
    shapeToken = regexp(headerBytes,'''shape''\s*:\s*\\(([^)]*)\\)','tokens','once');
    if isempty(descrToken) || isempty(shapeToken)
        error('Could not parse NPY header.');
    end
    descr = descrToken{1}; shapeText = shapeToken{1};
    values = str2double(strsplit(strtrim(shapeText),','));
    values = values(~isnan(values));
    machine = 'l';
    if descr(1)=='>', machine='b'; elseif descr(1)=='=', machine='n'; end
    dtype = descr(3:end);
    switch dtype
        case 'f8', precision='double';
        case 'f4', precision='single';
        case 'i8', precision='int64';
        case 'i4', precision='int32';
        case 'i2', precision='int16';
        case 'i1', precision='int8';
        case 'u8', precision='uint64';
        case 'u4', precision='uint32';
        case 'u2', precision='uint16';
        case 'u1', precision='uint8';
        otherwise, error('Unsupported NPY dtype: %s',dtype);
    end
    raw = fread(fid,Inf,[precision '=>' precision],machine);
    data = reshape(raw,fliplr(values));
    data = permute(data,[ndims(data):-1:1]);
end
