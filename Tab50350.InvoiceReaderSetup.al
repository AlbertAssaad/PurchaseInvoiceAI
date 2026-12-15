table 50350 "Invoice Reader Setup"
{
    Caption = 'Invoice Reader Setup';
    DataClassification = CustomerContent;
    fields
    {
        field(1; "Primary Key"; Code[10])
        {
            Caption = 'Primary Key';
            DataClassification = SystemMetadata;
        }
        field(2; "Ollama URL"; Text[250])
        {
            Caption = 'Ollama URL';
            DataClassification = CustomerContent;
        }
        field(3; Model; Text[100])
        {
            Caption = 'Model';
            DataClassification = CustomerContent;
        }
        field(4; "Non-Item G/L Account"; Code[20])
        {
            Caption = 'Non-Item G/L Account';
            DataClassification = CustomerContent;
            TableRelation = "G/L Account"."No.";
        }
        field(5; "Date Order"; Option)
        {
            Caption = 'Date Order';
            DataClassification = CustomerContent;
            OptionMembers = "Day First","Month First";
            OptionCaption = 'Day First,Month First';
        }
    }
    keys
    {
        key(PK; "Primary Key")
        {
            Clustered = true;
        }
    }
}