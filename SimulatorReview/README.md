# Orbidue transfer checks on iPhone Simulator

The QA branch builds the public hash-verified review interface plus the ledger import, export and system sharing changes. It omits the new cover artwork and disables feedback. XCUITest drives the standard iPhone and the three Duo layouts on one Apple Silicon iPhone simulator. Duo is a simulated layout.

Each test uses a disposable website data store, one excluded test ledger, a multilingual note and a partially refunded payment. The app opens the actual iOS share sheet, saves a tagged document using Files, then restarts with a blank test ledger. The picker must return that document and the restored values must match. The tests do not send messages to anyone or access cloud accounts. A missing system action fails the test.

To repeat locally use a clean iPhone Simulator. Run the assembly step and copy icons as in the workflow, then test the Orbidue shared scheme. The file picker tests create tagged documents in the simulator.
