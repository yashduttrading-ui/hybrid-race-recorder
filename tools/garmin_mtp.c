// Tiny MTP helper for the Garmin watch (macOS can't mount MTP devices).
//   garmin_mtp ls <folder_id>                 list files in a folder
//   garmin_mtp put <local> <name> <folder_id> copy a file onto the watch
//   garmin_mtp get <item_id> <local>          copy a file off the watch
//   garmin_mtp rm <item_id>                   delete a file on the watch
// Folder ids come from `mtp-folders` (GARMIN/Apps, GARMIN/Activity, ...).
// Build: clang -O2 -o garmin_mtp garmin_mtp.c -I/opt/homebrew/include -L/opt/homebrew/lib -lmtp
#include <libmtp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

static LIBMTP_mtpdevice_t *open_dev(void) {
    LIBMTP_Init();
    LIBMTP_raw_device_t *raw = NULL;
    int n = 0;
    LIBMTP_mtpdevice_t *dev = NULL;
    // uncached open so folder listings work
    if (LIBMTP_Detect_Raw_Devices(&raw, &n) == LIBMTP_ERROR_NONE && n > 0) {
        dev = LIBMTP_Open_Raw_Device_Uncached(&raw[0]);
    }
    if (!dev) {
        fprintf(stderr, "No MTP device found. Is the watch plugged in?\n");
        exit(1);
    }
    LIBMTP_Get_Storage(dev, LIBMTP_STORAGE_SORTBY_NOTSORTED);
    return dev;
}

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: ls <folder_id> | put <local> <name> <folder_id> | get <item_id> <local>\n");
        return 2;
    }
    LIBMTP_mtpdevice_t *dev = open_dev();
    uint32_t storage = dev->storage ? dev->storage->id : 0;
    int rc = 0;

    if (strcmp(argv[1], "ls") == 0) {
        uint32_t parent = (uint32_t)strtoul(argv[2], NULL, 10);
        LIBMTP_file_t *f = LIBMTP_Get_Files_And_Folders(dev, storage, parent);
        while (f) {
            printf("%u\t%llu\t%s\n", f->item_id, (unsigned long long)f->filesize, f->filename);
            LIBMTP_file_t *next = f->next;
            LIBMTP_destroy_file_t(f);
            f = next;
        }
    } else if (strcmp(argv[1], "put") == 0 && argc >= 5) {
        struct stat st;
        if (stat(argv[2], &st) != 0) {
            fprintf(stderr, "Local file not found: %s\n", argv[2]);
            return 1;
        }
        LIBMTP_file_t *f = LIBMTP_new_file_t();
        f->filename = strdup(argv[3]);
        f->filesize = (uint64_t)st.st_size;
        f->filetype = LIBMTP_FILETYPE_UNKNOWN;
        f->parent_id = (uint32_t)strtoul(argv[4], NULL, 10);
        f->storage_id = storage;
        rc = LIBMTP_Send_File_From_File(dev, argv[2], f, NULL, NULL);
        if (rc == 0) {
            printf("Sent %s as %s (item %u)\n", argv[2], argv[3], f->item_id);
        }
        LIBMTP_destroy_file_t(f);
    } else if (strcmp(argv[1], "rm") == 0) {
        uint32_t item = (uint32_t)strtoul(argv[2], NULL, 10);
        rc = LIBMTP_Delete_Object(dev, item);
        if (rc == 0) {
            printf("Deleted item %u\n", item);
        }
    } else if (strcmp(argv[1], "get") == 0 && argc >= 4) {
        uint32_t item = (uint32_t)strtoul(argv[2], NULL, 10);
        rc = LIBMTP_Get_File_To_File(dev, item, argv[3], NULL, NULL);
        if (rc == 0) {
            printf("Saved item %u to %s\n", item, argv[3]);
        }
    } else {
        fprintf(stderr, "Unknown command\n");
        rc = 2;
    }

    if (rc != 0) {
        LIBMTP_Dump_Errorstack(dev);
        LIBMTP_Clear_Errorstack(dev);
    }
    LIBMTP_Release_Device(dev);
    return rc ? 1 : 0;
}
