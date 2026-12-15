codeunit 50352 "Invoice Reader"
{
    var
        SystemPromptTok: Label 'You read vendor invoices. Return only a JSON object with these keys: vendorName, vendorVatNo, invoiceNo, invoiceDate (copied exactly as printed, without reformatting it), currency (ISO code), poReference, discountPercent, vatPercent, totalAmount, and lines, an array of objects with itemNo, description, quantity, unitOfMeasure and unitPrice. Use JSON numbers for numbers. Use an empty string for text that is not on the invoice. Do not calculate anything that is not printed on the invoice.', Locked = true;
        UserPromptTok: Label 'Read this invoice.', Locked = true;
        FileFilterTok: Label 'Invoices (*.pdf;*.jpg;*.jpeg;*.png)|*.pdf;*.jpg;*.jpeg;*.png', Locked = true;
        SelectFileTxt: Label 'Select a vendor invoice';
        PdfNotReadErr: Label 'The file %1 could not be read as a PDF.';
        NoAnswerErr: Label 'The AI service did not respond: %1';
        ServiceRefusedErr: Label 'The AI service returned an error: %1 %2.';
        BlockedErr: Label 'Outbound calls are blocked for this extension. Open Extension Management, click this extension, and turn on Allow HttpClient Requests.';
        NotJsonErr: Label 'The AI service response is not valid JSON.';
        NoContentErr: Label 'The AI service response has no message content.';
        ModelDidNotReturnJsonErr: Label 'The model did not answer with a JSON object.';
        VendorNotFoundErr: Label 'No vendor matches %1 (VAT registration no. %2). Create the vendor, then read the invoice again.';
        AlreadyEnteredErr: Label 'Vendor invoice %1 is already entered for vendor %2.';
        NoInvoiceNoErr: Label 'The model found no invoice number on the document.';
        NotANumberErr: Label 'The value %2 for %1 is not a number.';
        NotADateErr: Label 'The value %2 for %1 is not a date.';
        TotalMismatchMsg: Label 'Check this invoice before posting. The total printed on the invoice is %1, but the lines plus %2 percent VAT add up to %3.';

    procedure ReadInvoiceFromFile(): Code[20]
    var
        FileStream: InStream;
        FileName: Text;
        ImageBase64: Text;
        Invoice: JsonObject;
    begin
        if not UploadIntoStream(SelectFileTxt, '', FileFilterTok, FileName, FileStream) then
            exit('');
        ImageBase64 := GetImageAsBase64(FileStream, FileName);
        Invoice := AskModel(ImageBase64);
        exit(CreatePurchaseInvoice(Invoice));
    end;
    // The other procedures go here.
    local procedure GetImageAsBase64(FileStream: InStream; FileName: Text): Text
    var
        PdfDocument: Codeunit "PDF Document";
        Base64Convert: Codeunit "Base64 Convert";
        TempBlob: Codeunit "Temp Blob";
        ImageStream: InStream;
        ImageFormat: Enum "Image Format";
    begin
        if not FileName.ToLower().EndsWith('.pdf') then
            exit(Base64Convert.ToBase64(FileStream));
        if not PdfDocument.Load(FileStream) then
            Error(PdfNotReadErr, FileName);
        TempBlob.CreateInStream(ImageStream);
        if not PdfDocument.ConvertPdfToImage(ImageStream, ImageFormat::Png, 1) then
            Error(PdfNotReadErr, FileName);
        TempBlob.CreateInStream(ImageStream);
        exit(Base64Convert.ToBase64(ImageStream));
    end;

    local procedure AskModel(ImageBase64: Text) Invoice: JsonObject
    var
        Setup: Record "Invoice Reader Setup";
        Client: HttpClient;
        Content: HttpContent;
        ContentHeaders: HttpHeaders;
        Response: HttpResponseMessage;
        Body: JsonObject;
        Options: JsonObject;
        Messages: JsonArray;
        SystemMsg: JsonObject;
        UserMsg: JsonObject;
        Images: JsonArray;
        Envelope: JsonObject;
        ContentToken: JsonToken;
        BodyText: Text;
        ResponseText: Text;
    begin
        Setup.Get();
        Setup.TestField("Ollama URL");
        Setup.TestField(Model);
        SystemMsg.Add('role', 'system');
        SystemMsg.Add('content', SystemPromptTok);
        Messages.Add(SystemMsg);
        Images.Add(ImageBase64);
        UserMsg.Add('role', 'user');
        UserMsg.Add('content', UserPromptTok);
        UserMsg.Add('images', Images);
        Messages.Add(UserMsg);
        Options.Add('temperature', 0);
        Body.Add('model', Setup.Model);
        Body.Add('messages', Messages);
        Body.Add('stream', false);
        Body.Add('format', 'json');
        Body.Add('think', false);
        Body.Add('options', Options);
        Body.WriteTo(BodyText);
        Content.WriteFrom(BodyText);
        Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Type') then
            ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', 'application/json');
        Client.Timeout := 120000;
        if not Client.Post(Setup."Ollama URL" + '/api/chat', Content, Response) then
            Error(NoAnswerErr, GetLastErrorText());
        if not Response.IsSuccessStatusCode() then begin
            if Response.IsBlockedByEnvironment() then
                Error(BlockedErr);
            Error(ServiceRefusedErr, Response.HttpStatusCode(), Response.ReasonPhrase());
        end;
        Response.Content().ReadAs(ResponseText);
        if not Envelope.ReadFrom(ResponseText) then
            Error(NotJsonErr);
        if not Envelope.SelectToken('$.message.content', ContentToken) then
            Error(NoContentErr);
        if not Invoice.ReadFrom(ContentToken.AsValue().AsText()) then
            Error(ModelDidNotReturnJsonErr);
    end;

    local procedure GetText(Source: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Source.Get(KeyName, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure GetDecimal(Source: JsonObject; KeyName: Text) Result: Decimal
    var
        ValueText: Text;
    begin
        ValueText := GetText(Source, KeyName).Replace(',', '');
        if ValueText = '' then
            exit(0);
        if not Evaluate(Result, ValueText, 9) then
            Error(NotANumberErr, KeyName, ValueText);
    end;

    local procedure GetDate(Source: JsonObject; KeyName: Text) Result: Date
    var
        Setup: Record "Invoice Reader Setup";
        ValueText: Text;
        Parts: List of [Text];
        DayText: Text;
        MonthText: Text;
        Day: Integer;
        Month: Integer;
        Year: Integer;
    begin
        ValueText := GetText(Source, KeyName).Trim();
        if ValueText = '' then
            Error(NotADateErr, KeyName, ValueText);

        // 2026-12-03 has only one meaning, whatever the setup says.
        if Evaluate(Result, ValueText, 9) then
            exit;

        Parts := ValueText.Split('/', '.', '-');
        if Parts.Count() <> 3 then
            Error(NotADateErr, KeyName, ValueText);

        Setup.Get();
        if Setup."Date Order" = Setup."Date Order"::"Day First" then begin
            DayText := Parts.Get(1);
            MonthText := Parts.Get(2);
        end else begin
            MonthText := Parts.Get(1);
            DayText := Parts.Get(2);
        end;

        if not (Evaluate(Day, DayText) and Evaluate(Month, MonthText) and Evaluate(Year, Parts.Get(3))) then
            Error(NotADateErr, KeyName, ValueText);
        if Year < 100 then
            Year += 2000;
        if (Month < 1) or (Month > 12) or (Day < 1) or (Day > 31) then
            Error(NotADateErr, KeyName, ValueText);

        Result := DMY2Date(Day, Month, Year);
    end;

    local procedure CreatePurchaseInvoice(Invoice: JsonObject): Code[20]
    var
        Vendor: Record Vendor;
        PurchHeader: Record "Purchase Header";
        LinesToken: JsonToken;
        LineToken: JsonToken;
        VendorInvoiceNo: Code[35];
        DiscountPct: Decimal;
        LineNo: Integer;
    begin
        FindVendor(Invoice, Vendor);
        VendorInvoiceNo := CopyStr(GetText(Invoice, 'invoiceNo'), 1, MaxStrLen(VendorInvoiceNo));
        if VendorInvoiceNo = '' then
            Error(NoInvoiceNoErr);
        CheckNotAlreadyEntered(Vendor."No.", VendorInvoiceNo);
        PurchHeader.Init();
        PurchHeader."Document Type" := PurchHeader."Document Type"::Invoice;
        PurchHeader.Insert(true);
        PurchHeader.Validate("Buy-from Vendor No.", Vendor."No.");
        PurchHeader.Validate("Vendor Invoice No.", VendorInvoiceNo);
        PurchHeader.Validate("Document Date", GetDate(Invoice, 'invoiceDate'));
        PurchHeader.Validate("Currency Code", GetCurrencyCode(Invoice));
        PurchHeader.Validate("Your Reference",
            CopyStr(GetText(Invoice, 'poReference'), 1, MaxStrLen(PurchHeader."Your Reference")));
        PurchHeader.Modify(true);
        DiscountPct := GetDecimal(Invoice, 'discountPercent');
        if Invoice.Get('lines', LinesToken) then
            foreach LineToken in LinesToken.AsArray() do begin
                LineNo += 10000;
                AddLine(PurchHeader, LineToken.AsObject(), LineNo, DiscountPct);
            end;
        CheckTotal(PurchHeader, Invoice);
        exit(PurchHeader."No.");
    end;

    local procedure FindVendor(Invoice: JsonObject; var Vendor: Record Vendor)
    var
        VatNo: Text;
        VendorName: Text;
    begin
        VatNo := GetText(Invoice, 'vendorVatNo');
        VendorName := GetText(Invoice, 'vendorName');
        if VatNo <> '' then begin
            Vendor.SetRange("VAT Registration No.", CopyStr(VatNo, 1, MaxStrLen(Vendor."VAT Registration No.")));
            if Vendor.FindFirst() then
                exit;
            Vendor.Reset();
        end;
        if VendorName <> '' then begin
            Vendor.SetFilter(Name, '@%1', VendorName);
            if Vendor.FindFirst() then
                exit;
        end;
        Error(VendorNotFoundErr, VendorName, VatNo);
    end;

    local procedure CheckNotAlreadyEntered(VendorNo: Code[20]; VendorInvoiceNo: Code[35])
    var
        PurchHeader: Record "Purchase Header";
        PurchInvHeader: Record "Purch. Inv. Header";
    begin
        PurchHeader.SetRange("Document Type", PurchHeader."Document Type"::Invoice);
        PurchHeader.SetRange("Buy-from Vendor No.", VendorNo);
        PurchHeader.SetRange("Vendor Invoice No.", VendorInvoiceNo);
        if not PurchHeader.IsEmpty() then
            Error(AlreadyEnteredErr, VendorInvoiceNo, VendorNo);
        PurchInvHeader.SetRange("Buy-from Vendor No.", VendorNo);
        PurchInvHeader.SetRange("Vendor Invoice No.", VendorInvoiceNo);
        if not PurchInvHeader.IsEmpty() then
            Error(AlreadyEnteredErr, VendorInvoiceNo, VendorNo);
    end;

    local procedure GetCurrencyCode(Invoice: JsonObject): Code[10]
    var
        GLSetup: Record "General Ledger Setup";
        CurrencyCode: Code[10];
    begin
        CurrencyCode := CopyStr(GetText(Invoice, 'currency'), 1, MaxStrLen(CurrencyCode));
        GLSetup.Get();
        if CurrencyCode = GLSetup."LCY Code" then
            exit('');
        exit(CurrencyCode);
    end;

    local procedure AddLine(PurchHeader: Record "Purchase Header"; InvoiceLine: JsonObject; LineNo: Integer; DiscountPct: Decimal)
    var
        Setup: Record "Invoice Reader Setup";
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PurchLine: Record "Purchase Line";
        ItemNo: Code[20];
        UnitOfMeasure: Code[10];
    begin
        ItemNo := CopyStr(GetText(InvoiceLine, 'itemNo'), 1, MaxStrLen(ItemNo));
        UnitOfMeasure := CopyStr(GetText(InvoiceLine, 'unitOfMeasure'), 1, MaxStrLen(UnitOfMeasure));
        PurchLine.Init();
        PurchLine."Document Type" := PurchHeader."Document Type";
        PurchLine."Document No." := PurchHeader."No.";
        PurchLine."Line No." := LineNo;
        if (ItemNo <> '') and Item.Get(ItemNo) then begin
            PurchLine.Validate(Type, PurchLine.Type::Item);
            PurchLine.Validate("No.", ItemNo);
        end else begin
            Setup.Get();
            Setup.TestField("Non-Item G/L Account");
            PurchLine.Validate(Type, PurchLine.Type::"G/L Account");
            PurchLine.Validate("No.", Setup."Non-Item G/L Account");
        end;
        PurchLine.Description := CopyStr(GetText(InvoiceLine, 'description'), 1, MaxStrLen(PurchLine.Description));
        PurchLine.Validate(Quantity, GetDecimal(InvoiceLine, 'quantity'));
        if (PurchLine.Type = PurchLine.Type::Item) and ItemUnitOfMeasure.Get(ItemNo, UnitOfMeasure) then
            PurchLine.Validate("Unit of Measure Code", UnitOfMeasure);
        PurchLine.Validate("Direct Unit Cost", GetDecimal(InvoiceLine, 'unitPrice'));
        PurchLine.Validate("Line Discount %", DiscountPct);
        PurchLine.Insert(true);
    end;

    local procedure CheckTotal(PurchHeader: Record "Purchase Header"; Invoice: JsonObject)
    var
        PurchLine: Record "Purchase Line";
        VatPct: Decimal;
        PrintedTotal: Decimal;
        ExpectedTotal: Decimal;
    begin
        PurchLine.SetRange("Document Type", PurchHeader."Document Type");
        PurchLine.SetRange("Document No.", PurchHeader."No.");
        PurchLine.CalcSums("Line Amount");
        VatPct := GetDecimal(Invoice, 'vatPercent');
        PrintedTotal := GetDecimal(Invoice, 'totalAmount');
        ExpectedTotal := Round(PurchLine."Line Amount" * (1 + VatPct / 100), 0.01);
        if Abs(ExpectedTotal - PrintedTotal) > 0.01 then
            Message(TotalMismatchMsg, PrintedTotal, VatPct, ExpectedTotal);
    end;
}