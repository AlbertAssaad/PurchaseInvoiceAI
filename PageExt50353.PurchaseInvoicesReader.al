pageextension 50353 "Purchase Invoices Reader" extends "Purchase Invoices"
{
    actions
    {
        addlast(Processing)
        {
            action(ReadInvoiceWithAI)
            {
                Caption = 'Read Invoice with AI';
                ApplicationArea = All;
                Image = Import;
                ToolTip = 'Reads a vendor invoice file with a local AI model and creates a purchase invoice from it.';
                trigger OnAction()
                var
                    PurchHeader: Record "Purchase Header";
                    InvoiceReader: Codeunit "Invoice Reader";
                    NewInvoiceNo: Code[20];
                begin
                    NewInvoiceNo := InvoiceReader.ReadInvoiceFromFile();
                    if NewInvoiceNo = '' then
                        exit;
                    PurchHeader.Get(PurchHeader."Document Type"::Invoice, NewInvoiceNo);
                    Page.Run(Page::"Purchase Invoice", PurchHeader);
                end;
            }
        }
    }
}