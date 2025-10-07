| File                             | Description                                                                                                                 |
| -------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| **`convert_and_organize.sh`**    | Converts raw DICOM data to NIfTI format and organizes the dataset into BIDS structure.                                      |
| **`preprocessing.sh`**           | Performs diffusion preprocessing (denoising, motion correction, bias field correction, etc.) on each subject.               |
| **`pe_json_fix.py`**             | Fixes phase-encoding direction inconsistencies in JSON sidecar files for proper preprocessing.                              |
| **`batch_connectomes.sh`**       | Final/Fixed batch builder. For each subject: prepares T1, registers MNI→T1, pushes atlas to DWI (atlas_in_dwi_uint16.mif), then builds the connectome (SIFT2 when weights exist; counts fallback). Includes basic QC (empty nodes & non-zeros). |
| **`build_connectomes_light.sh`** | Older/light version. Assumes the atlas is already in DWI space. Filters tractogram by weight, exports matching SIFT2 weights, then builds the connectome + a tiny QC summary.               |
