# Ask Local

Open **Ask Local.app** in Finder. It uses the Ollama installation on this Mac. If Ollama is closed, the app tries to start it when you load documents.

1. Click **Choose files or folder** (⌘O). You can select multiple items. Folders include subfolders. To try it without your files, click **Try a sample document** and then **Ask**.
2. Wait for **Ready for questions**. A large folder can take several minutes. Check below the filenames for any warnings.
3. Enter a question and press Return. Include the topic, names or dates in each question. The previous question and answer are not sent with the next one.
4. Compare the answer with **Source excerpts**. Each excerpt has a filename and, for PDFs, the page number counted from the start of the file. **Show in Finder** locates the original.
5. Use **Change selection** to replace the current set or **Clear** to discard it. Neither changes the original documents.

## How it works

Ask Local sends text only to the Ollama API at `127.0.0.1:11434`. It uses the downloaded `nomic-embed-text` model for search and `llama3.2:3b` for answers. It checks for both before indexing. There is no cloud fallback, web search or automatic model download. The search index and current answer live in app memory. Quit with ⌘Q to end a session. The next session builds a fresh index. If a file changes, reselect it to pick up edits.

Search combines word matches with similarity to the question and sends up to five excerpts to Llama. This works best for specific questions. A result can miss relevant text or give an incorrect answer. The excerpts show what the model received, and the model can omit or misplace citation numbers. Check the original before relying on an answer. Asking about totals across an entire folder or spreadsheet may give incomplete results.

## File support

- Searchable PDF files up to 150 MiB. Pages containing only images need OCR first.
- Word (.docx), RTF, Markdown (.md or .markdown), TXT, CSV and TSV files up to 15 MiB each. Tables are read as text.
- Folder searches skip hidden items, packages and symbolic links. Choose files downloaded to this Mac. Locked PDFs, inaccessible files and unsupported formats may be skipped.

## Development

The app was built for Apple silicon with the installed Swift command-line tools. To rebuild after quitting the app, run `./build.sh`. To run the local parsing and retrieval checks, run `./build.sh test`. No external packages are needed.
