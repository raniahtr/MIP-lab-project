#!/bin/bash

###############################################################################
# DWI Preprocessing Pipeline (Batch)
#
# ⚠️ IMPORTANT:
# This script assumes the data has been organized and renamed by:
#     ./Organize.sh
#
# Directory structure should be:
#   Preproc/
#     ├── sub-001/
#     │     ├── sub-001_AP_A_dwi.nii.gz
#     │     ├── sub-001_AP_P_dwi.nii.gz (optional)
#     │     ├── sub-001_T1w.nii.gz
#     │     └── ...
###############################################################################

# -------- PATCH A (helper) ---------------------------------------------------
# Read TRT (TotalReadoutTime) from JSON; else compute from EES & ReconMatrixPE; else fallback
read_trt_from_json() {
  local json="$1"
  if command -v jq >/dev/null 2>&1 && [[ -f "$json" ]]; then
    local trt
    trt=$(jq -r '.TotalReadoutTime // empty' "$json" 2>/dev/null)
    if [[ -n "$trt" && "$trt" != "null" ]]; then
      echo "$trt"; return 0
    fi
    local ees rpe
    ees=$(jq -r '.EffectiveEchoSpacing // .EstimatedEffectiveEchoSpacing // empty' "$json" 2>/dev/null)
    rpe=$(jq -r '.ReconMatrixPE // .AcquisitionMatrixPE // .PhaseEncodingSteps // empty' "$json" 2>/dev/null)
    if [[ -n "$ees" && -n "$rpe" && "$ees" != "null" && "$rpe" != "null" ]]; then
      awk -v ees="$ees" -v rpe="$rpe" 'BEGIN{printf "%.7f", ees*(rpe-1)}'
      return 0
    fi
  fi
  # Default fallback if nothing found
  echo "0.0450000"
  return 0
}
# ---------------------------------------------------------------------------

BASE_DIR="/media/RCPNAS/Data/Delirium/Delirium_Rania/Preproc"
cd "$BASE_DIR" || { echo "ERROR: Could not cd to $BASE_DIR"; exit 1; }
# --------------------------------------------------------------------------
# Compatibility layer: map PE-tagged files (AP_A, AP_P) to AP / PA names
# so the rest of the pipeline finds them.
# --------------------------------------------------------------------------
for subj_folder in sub-*; do
  [ -d "$subj_folder" ] || continue
  cd "$BASE_DIR/$subj_folder" || continue

  if [ -f "${subj_folder}_AP_A_dwi.nii.gz" ]; then
    ln -sf "${subj_folder}_AP_A_dwi.nii.gz"  "${subj_folder}_AP_dwi.nii.gz"
    ln -sf "${subj_folder}_AP_A_dwi.bval"     "${subj_folder}_AP_dwi.bval"
    ln -sf "${subj_folder}_AP_A_dwi.bvec"     "${subj_folder}_AP_dwi.bvec"
    [ -f "${subj_folder}_AP_A_dwi.json" ] && \
      ln -sf "${subj_folder}_AP_A_dwi.json" "${subj_folder}_AP_dwi.json"
  fi

  if [ -f "${subj_folder}_AP_P_dwi.nii.gz" ]; then
    ln -sf "${subj_folder}_AP_P_dwi.nii.gz"  "${subj_folder}_PA_dwi.nii.gz"
    ln -sf "${subj_folder}_AP_P_dwi.bval"     "${subj_folder}_PA_dwi.bval"
    ln -sf "${subj_folder}_AP_P_dwi.bvec"     "${subj_folder}_PA_dwi.bvec"
    [ -f "${subj_folder}_AP_P_dwi.json" ] && \
      ln -sf "${subj_folder}_AP_P_dwi.json" "${subj_folder}_PA_dwi.json"
  fi

  cd "$BASE_DIR"
done

for subj_folder in sub-*; do
  [ -d "$subj_folder" ] || continue
  echo "Processing subject folder: $subj_folder"

  SUBJ_PREFIX="$subj_folder"

  AP_DWI_NII="$BASE_DIR/$subj_folder/${SUBJ_PREFIX}_AP_dwi.nii.gz"
  AP_DWI_BVAL="$BASE_DIR/$subj_folder/${SUBJ_PREFIX}_AP_dwi.bval"
  AP_DWI_BVEC="$BASE_DIR/$subj_folder/${SUBJ_PREFIX}_AP_dwi.bvec"

  PA_DWI_NII="$BASE_DIR/$subj_folder/${SUBJ_PREFIX}_PA_dwi.nii.gz"
  PA_DWI_BVAL="$BASE_DIR/$subj_folder/${SUBJ_PREFIX}_PA_dwi.bval"
  PA_DWI_BVEC="$BASE_DIR/$subj_folder/${SUBJ_PREFIX}_PA_dwi.bvec"

  MISSING_AP=false
  MISSING_PA=false

  if [[ ! -f "$AP_DWI_NII" || ! -f "$AP_DWI_BVAL" || ! -f "$AP_DWI_BVEC" ]]; then
    echo "WARNING: AP DWI files not found for $subj_folder."
    MISSING_AP=true
  fi

  if [[ ! -f "$PA_DWI_NII" || ! -f "$PA_DWI_BVAL" || ! -f "$PA_DWI_BVEC" ]]; then
    echo "WARNING: PA DWI files not found for $subj_folder."
    MISSING_PA=true
  fi

  if $MISSING_AP && $MISSING_PA; then
    echo "ERROR: Both AP and PA DWI files are missing for $subj_folder."
    read -rp "Do you want to continue WITHOUT distortion correction for this subject? (y/n): " yn
    case $yn in
      [Yy]*) echo "Continuing without diffusion preprocessing for $subj_folder."; cd "$BASE_DIR" || exit; continue;;
      * ) echo "Skipping subject $subj_folder."; cd "$BASE_DIR" || exit; continue;;
    esac
  fi

  if ! $MISSING_AP; then
    DWI_NII="$AP_DWI_NII"
    DWI_BVAL="$AP_DWI_BVAL"
    DWI_BVEC="$AP_DWI_BVEC"
    DWI_PREFIX="${SUBJ_PREFIX}_AP_dwi"
  elif ! $MISSING_PA; then
    DWI_NII="$PA_DWI_NII"
    DWI_BVAL="$PA_DWI_BVAL"
    DWI_BVEC="$PA_DWI_BVEC"
    DWI_PREFIX="${SUBJ_PREFIX}_PA_dwi"
  fi

  cd "$BASE_DIR/$subj_folder" || { echo "Cannot cd to $subj_folder"; cd "$BASE_DIR"; continue; }

  echo "Converting diffusion data to .mif"
  mrconvert "$DWI_NII" "${SUBJ_PREFIX}_dwi.mif" -fslgrad "$DWI_BVEC" "$DWI_BVAL" -force

  if ! $MISSING_AP; then
    cp "$AP_DWI_BVAL" "${SUBJ_PREFIX}_AP.bval"
    cp "$AP_DWI_BVEC" "${SUBJ_PREFIX}_AP.bvec"
  fi
  if ! $MISSING_PA; then
    cp "$PA_DWI_BVAL" "${SUBJ_PREFIX}_PA.bval"
    cp "$PA_DWI_BVEC" "${SUBJ_PREFIX}_PA.bvec"
  fi

  echo "Denoising..."
  dwidenoise "${SUBJ_PREFIX}_dwi.mif" "${SUBJ_PREFIX}_den.mif" -noise noise.mif

  echo "Removing Gibbs ringing..."
  mrdegibbs "${SUBJ_PREFIX}_den.mif" "${SUBJ_PREFIX}_den_unr.mif"

  # -------- PATCH B (prefer dwifslpreproc if SE-EPI fmaps exist) -----------
  FWD_EPI="${SUBJ_PREFIX}_dir-AP_epi.nii.gz"
  REV_EPI="${SUBJ_PREFIX}_dir-PA_epi.nii.gz"
  if [[ -f "$FWD_EPI" && -f "$REV_EPI" ]]; then
    echo "Found SE-EPI fieldmaps — using dwifslpreproc (rpe_pair)."
    mrconvert "$DWI_NII" dwi_input.mif -fslgrad "$DWI_BVEC" "$DWI_BVAL" -force

    dwifslpreproc dwi_input.mif "${SUBJ_PREFIX}_den_preproc.mif" \
      -rpe_pair -se_epi "$FWD_EPI","$REV_EPI" -pe_dir AP \
      -eddy_options " --slm=linear " -nocleanup -force

    # Export merged grads for later steps
    mrinfo "${SUBJ_PREFIX}_den_preproc.mif" -export_grad_fsl bvecs.txt bvals.txt

  elif ! $MISSING_AP && ! $MISSING_PA; then
    # -------------------- ORIGINAL MANUAL TOPUP+EDDY BLOCK ------------------
    echo "Running manual topup + eddy distortion correction..."

    mrconvert "$AP_DWI_NII" "${SUBJ_PREFIX}_AP_dwi_new.mif" -fslgrad "$AP_DWI_BVEC" "$AP_DWI_BVAL"
    mrconvert "$PA_DWI_NII" "${SUBJ_PREFIX}_PA_dwi_new.mif" -fslgrad "$PA_DWI_BVEC" "$PA_DWI_BVAL"

    mrcat "${SUBJ_PREFIX}_AP_dwi_new.mif" "${SUBJ_PREFIX}_PA_dwi_new.mif" -axis 3 "${SUBJ_PREFIX}_merged_dwi.mif"

    (tr -d '\n' < "${SUBJ_PREFIX}_AP.bval"; echo -n " "; tr -d '\n' < "${SUBJ_PREFIX}_PA.bval"; echo) | awk '{$1=$1; print}' > bvals.txt
    paste -d ' ' <(awk 'NR==1' "${SUBJ_PREFIX}_AP.bvec") <(awk 'NR==1' "${SUBJ_PREFIX}_PA.bvec") > bvecs_x.txt
    paste -d ' ' <(awk 'NR==2' "${SUBJ_PREFIX}_AP.bvec") <(awk 'NR==2' "${SUBJ_PREFIX}_PA.bvec") > bvecs_y.txt
    paste -d ' ' <(awk 'NR==3' "${SUBJ_PREFIX}_AP.bvec") <(awk 'NR==3' "${SUBJ_PREFIX}_PA.bvec") > bvecs_z.txt
    cat bvecs_x.txt bvecs_y.txt bvecs_z.txt > bvecs.txt
    rm bvecs_x.txt bvecs_y.txt bvecs_z.txt

    # -------- PATCH A usage (auto acqparams from JSON) ---------------------
    AP_JSON="${SUBJ_PREFIX}_AP_dwi.json"
    PA_JSON="${SUBJ_PREFIX}_PA_dwi.json"
    TRT_AP=""; TRT_PA=""
    [[ -f "$AP_JSON" ]] && TRT_AP=$(read_trt_from_json "$AP_JSON")
    [[ -f "$PA_JSON" ]] && TRT_PA=$(read_trt_from_json "$PA_JSON")
    TRT="${TRT_AP:-${TRT_PA:-0.0450000}}"

    cat > acqparams.txt <<EOF
0 -1 0 ${TRT}
0  1 0 ${TRT}
EOF
    # -----------------------------------------------------------------------

    # Export merged DWI to both .mif and .nii.gz formats
    mrconvert "${SUBJ_PREFIX}_merged_dwi.mif" dwi_merged.mif \
      -export_grad_fsl bvecs.txt bvals.txt -force

    mrconvert "${SUBJ_PREFIX}_merged_dwi.mif" dwi_merged.nii.gz \
      -export_grad_fsl bvecs.txt bvals.txt -force

    dwiextract "${SUBJ_PREFIX}_AP_dwi.mif" -bzero "${SUBJ_PREFIX}_AP_b0s.mif"
    dwiextract "${SUBJ_PREFIX}_PA_dwi.mif" -bzero "${SUBJ_PREFIX}_PA_b0s.mif"

    mrmath "${SUBJ_PREFIX}_AP_b0s.mif" mean mean_b0_AP.mif -axis 3
    mrmath "${SUBJ_PREFIX}_PA_b0s.mif" mean mean_b0_PA.mif -axis 3

    mrconvert mean_b0_AP.mif mean_b0_AP.nii.gz
    mrconvert mean_b0_PA.mif mean_b0_PA.nii.gz
    fslmerge -t mean_b0_pair.nii.gz mean_b0_AP.nii.gz mean_b0_PA.nii.gz

    topup --imain=mean_b0_pair.nii.gz --datain=acqparams.txt --config=b02b0.cnf --out=topup_results --iout=topup_corrected_b0.nii.gz

    N_AP=$(mrinfo "${SUBJ_PREFIX}_AP_dwi.mif" -size | awk '{print $4}')
    N_PA=$(mrinfo "${SUBJ_PREFIX}_PA_dwi.mif" -size | awk '{print $4}')
    index_file=""
    for ((i=1; i<=N_AP; i++)); do index_file+="1 "; done
    for ((i=1; i<=N_PA; i++)); do index_file+="2 "; done
    echo "$index_file" > index.txt

    echo "Generating brain mask for eddy..."
    dwi2mask dwi_merged.mif mask.mif
    # Convert brain mask
    mrconvert mask.mif mask.nii.gz

    eddy \
      --imain=dwi_merged.nii.gz \
      --mask=mask.nii.gz \
      --acqp=acqparams.txt \
      --index=index.txt \
      --bvecs=bvecs.txt \
      --bvals=bvals.txt \
      --topup=topup_results \
      --out=eddy_corrected \
      --verbose
    if [ ! -f eddy_corrected.nii.gz ]; then
        echo "ERROR: Eddy failed for $SUBJ_PREFIX — skipping subject."
        cd "$BASE_DIR"
        continue
    fi
    mrconvert eddy_corrected.nii.gz "${SUBJ_PREFIX}_den_preproc.mif"  -fslgrad bvecs.txt bvals.txt -force

  else
    echo "Skipping distortion correction (only one phase encoding direction present)."
    cp "${SUBJ_PREFIX}_den_unr.mif" "${SUBJ_PREFIX}_den_preproc.mif" -f
  fi
  # -------- END PATCH B -----------------------------------------------------

  echo "Running bias field correction..."
  dwibiascorrect fsl "${SUBJ_PREFIX}_den_preproc.mif" "${SUBJ_PREFIX}_den_preproc_unbiased.mif" -bias bias.mif


  echo "Generating brain mask..."
  dwi2mask "${SUBJ_PREFIX}_den_preproc_unbiased.mif" mask_unbiased.mif

  echo "Estimating response functions (WM And Single Shell)"
  dwi2response tournier "${SUBJ_PREFIX}_den_preproc_unbiased.mif" \
    "${SUBJ_PREFIX}_wm_response.txt" \
     -mask mask_unbiased.mif -force

  echo "Estimating WM FODs (single-shell CSD)…"
  dwi2fod csd "${SUBJ_PREFIX}_den_preproc_unbiased.mif" \
    "${SUBJ_PREFIX}_wm_response.txt" \
    "${SUBJ_PREFIX}_wmfod.mif" \
    -mask mask_unbiased.mif -force

  echo "Normalizing WM FODs..."
  mtnormalise "${SUBJ_PREFIX}_wmfod.mif" "${SUBJ_PREFIX}_wmfod_norm.mif" \
  -mask mask_unbiased.mif


  echo "Converting anatomical images to .mif..."
  T1_NII="${SUBJ_PREFIX}_T1w.nii.gz"
  if [ -f "$T1_NII" ]; then
      mrconvert "$T1_NII" T1.mif -force
  else
      echo "WARNING: T1w image not found for $subj_folder"
  fi

  echo "Generating 5tt image..."
  5ttgen fsl T1.mif 5tt_nocoreg.mif

  echo "Extracting and averaging b=0 volumes to create mean_b0.mif..."
  dwiextract "${SUBJ_PREFIX}_den_preproc_unbiased.mif" - -bzero | mrmath - mean mean_b0.mif -axis 3 -force
  if [ ! -f mean_b0.mif ]; then
      echo "ERROR: mean_b0.mif not created. Exiting."
      exit 1
  fi

  echo "Coregistering DWI to structural..."
  mrconvert mean_b0.mif mean_b0.nii.gz -force
  mrconvert 5tt_nocoreg.mif 5tt_nocoreg.nii.gz -force
  fslroi 5tt_nocoreg.nii.gz 5tt_vol0.nii.gz 0 1
  flirt -in mean_b0.nii.gz -ref 5tt_vol0.nii.gz -interp nearestneighbour -dof 6 -omat diff2struct_fsl.mat
  transformconvert diff2struct_fsl.mat mean_b0.nii.gz 5tt_nocoreg.nii.gz flirt_import diff2struct_mrtrix.txt
  mrtransform 5tt_nocoreg.mif -linear diff2struct_mrtrix.txt -inverse 5tt_coreg.mif
  5tt2gmwmi 5tt_coreg.mif gmwmSeed_coreg.mif

  echo "Fitting tensor..."
  dwi2tensor -mask mask_unbiased.mif "${SUBJ_PREFIX}_den_preproc_unbiased.mif" tensor.mif

  echo "Creating DTI scalar maps..."
  tensor2metric tensor.mif -fa "${SUBJ_PREFIX}_FA.nii" -adc "${SUBJ_PREFIX}_MD.nii" -ad "${SUBJ_PREFIX}_AD.nii" -rd "${SUBJ_PREFIX}_RD.nii"

  echo "Generating ACT-based tractogram..."
  tckgen "${SUBJ_PREFIX}_wmfod_norm.mif" "${SUBJ_PREFIX}_tracks_10M.tck" \
    -act 5tt_coreg.mif -backtrack -seed_gmwmi gmwmSeed_coreg.mif \
    -nthreads 8 -maxlength 250 -cutoff 0.06 -select 10000000

  echo "Filtering with SIFT2..."
  tcksift2 "${SUBJ_PREFIX}_tracks_10M.tck" "${SUBJ_PREFIX}_wmfod_norm.mif" \
    "${SUBJ_PREFIX}_sift_1M.txt" -act 5tt_coreg.mif \
    -out_mu "${SUBJ_PREFIX}_sift_mu.txt" \
    -out_coeffs "${SUBJ_PREFIX}_sift_coeffs.txt" -nthreads 8

  tckedit "${SUBJ_PREFIX}_tracks_10M.tck" \
    "${SUBJ_PREFIX}_filtered.tck" \
    -tck_weights_in "${SUBJ_PREFIX}_sift_1M.txt" \
    -minweight 0.001

  cd "$BASE_DIR" || exit
done

echo "All subjects processed."
