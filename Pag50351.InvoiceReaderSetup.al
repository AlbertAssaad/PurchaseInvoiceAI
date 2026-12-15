page 50351 "Invoice Reader Setup"
{
    Caption = 'Invoice Reader Setup';
    PageType = Card;
    SourceTable = "Invoice Reader Setup";
    InsertAllowed = false;
    DeleteAllowed = false;
    UsageCategory = Administration;
    ApplicationArea = All;
    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';
                field("Ollama URL"; Rec."Ollama URL")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the address of the Ollama server, without a path.';
                }
                field(Model; Rec.Model)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the vision model that reads the invoice.';
                }
                field("Non-Item G/L Account"; Rec."Non-Item G/L Account")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the G/L account used for invoice lines that are not items, such as delivery.';
                }
                field("Date Order"; Rec."Date Order")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies how to read printed dates such as 05/12/2026: day first (5 December) or month first (12 May).';
                }
            }
        }
    }
    trigger OnOpenPage()
    begin
        if not Rec.Get() then begin
            Rec.Init();
            Rec.Insert();
        end;
    end;
}