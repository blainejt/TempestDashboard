#!/bin/bash -e
# FB Changed (20261218): created this stage script. The stage starts from the
# full Raspberry Pi OS Desktop built by stage4. After the copy, the earlier
# stage copies are removed to keep the runner disk small during image export.
if [ ! -d "${ROOTFS_DIR}" ]; then
	copy_previous
fi

# FB Changed (20261218): remove earlier stage copies. Only this stage root
# file system is needed for the image export.
for old_stage in stage0 stage1 stage2 stage3 stage4; do
	if [ -d "${WORK_DIR}/${old_stage}" ] && [ "${WORK_DIR}/${old_stage}" != "${STAGE_WORK_DIR}" ]; then
		case "${WORK_DIR}/${old_stage}" in
			"${WORK_DIR}/"*) rm -rf "${WORK_DIR}/${old_stage}" ;;
		esac
	fi
done
