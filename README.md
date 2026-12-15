# PurchaseInvoiceAI

A Business Central extension that reads a vendor invoice (PDF or image) with a local AI model and creates a purchase invoice from it. Nothing is posted. The new invoice opens so you can review it first.

This is the code for Part 9 of my AL development series on Medium:
[AL Development in Business Central, Part 9: Reading Vendor Invoices with a Local AI Model](https://medium.com/@albertassaad/al-development-in-business-central-part-9-reading-vendor-invoices-with-a-local-ai-model-ee244410ea06)

The Ollama setup it relies on is covered in [Part 8: Calling an AI Model](https://medium.com/@albertassaad/al-development-in-business-central-part-8-calling-an-ai-model-cb1d0322612c).

## What it does

1. You choose **Read Invoice with AI** on the **Purchase Invoices** list and select a file (`.pdf`, `.jpg`, `.jpeg` or `.png`).
2. The extension sends the image to `qwen3.5:4b` running in Ollama and asks for the invoice as JSON.
3. It matches the vendor by VAT registration number, then by name. If no vendor matches, it stops and creates nothing.
4. It stops if that vendor invoice number is already entered or posted for the vendor.
5. It creates the purchase invoice header and lines. A line whose item number exists becomes an Item line. Any other line becomes a G/L Account line on the account from the setup page.
6. It compares the printed total with the lines plus VAT and shows a message if they don't match.

## Objects

ID range 50350 to 50399.

| ID | Type | Name | File |
|---|---|---|---|
| 50350 | Table | Invoice Reader Setup | `Tab50350.InvoiceReaderSetup.al` |
| 50351 | Page | Invoice Reader Setup | `Pag50351.InvoiceReaderSetup.al` |
| 50352 | Codeunit | Invoice Reader | `Cod50352.InvoiceReader.al` |
| 50353 | Page extension | Purchase Invoices Reader (extends Purchase Invoices) | `PageExt50353.PurchaseInvoicesReader.al` |

## Requirements

- A Business Central container in Docker (the series uses one named `bcserver`).
- Ollama on the Windows host with the `qwen3.5:4b` model pulled, and the environment variable `OLLAMA_HOST` set to `0.0.0.0`.
- The container's default gateway address in the server setting `NavHttpClientAntiSSRFAllowedAddresses`. Find it with `docker exec bcserver ipconfig`, add it with `Set-NAVServerConfiguration`, and restart the server instance.
- **Allow HttpClient Requests** turned on for this extension in **Extension Management**.

## Setup

Open **Invoice Reader Setup** from Tell Me and fill in:

| Field | Value |
|---|---|
| Ollama URL | The gateway address with port 11434 and no path, for example `http://172.28.32.1:11434` |
| Model | `qwen3.5:4b` |
| Non-Item G/L Account | An expense account with Direct Posting on and a Gen. Prod. Posting Group, used for lines that are not items |
| Date Order | Day First or Month First, for how the vendor prints dates such as `05/12/2026` |

## Sample invoices

The `Invoices` folder has test files:

- `invoice-01-clean-northwind.pdf`: a clean PDF from Northwind Office Supplies LLC.
- `invoice-02-scanned-northwind.pdf` and `.jpg`: the same invoice as a tilted, stamped scan. Use it to test reading a scan and the duplicate check.
- `invoice-03-new-vendor-cedarline.pdf`: an EUR invoice from a vendor that doesn't exist yet, with a delivery line that becomes a G/L Account line.

To match the first two, create a vendor named `Northwind Office Supplies LLC` with VAT Registration No. `LB-445-210-778`.
