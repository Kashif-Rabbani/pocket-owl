// SPDX-License-Identifier: GPL-3.0-or-later
// Private, read-only Accessibility call used by WindowKit (replaces Rectangle's bridging header).
#ifndef NOOK_CAXPRIVATE_SHIM_H
#define NOOK_CAXPRIVATE_SHIM_H

#include <ApplicationServices/ApplicationServices.h>

AXError _AXUIElementGetWindow(AXUIElementRef element, uint32_t *identifier);

#endif
