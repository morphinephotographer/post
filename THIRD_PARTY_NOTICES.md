# Third-party notices

This software is based in part on the work of the Independent JPEG Group.

post. statically links the libjpeg API from unmodified libjpeg-turbo 3.2.1
(IJG License; SIMD under zlib License, build system under BSD-3-Clause).
No TurboJPEG, cjpeg/djpeg, libspng, or other downloaded runtime dependencies
are linked. System Apple frameworks and system zlib are used.

Exact original notices are in Vendor/libjpeg-turbo-3.2.1.tar.gz:
LICENSE.md, README.ijg, and individual source headers. LICENSE.md and
README.ijg are also bundled in post.app/Contents/Resources/Licenses.
The three public configuration/API headers are copied without modification.

Source: https://github.com/libjpeg-turbo/libjpeg-turbo/releases/tag/3.2.1
Archive SHA-256: c27ad72a68da151177929aa969ae773a2da5ac2af9ce946079314fdac8cece7f

JPEGli was evaluated as a source/build candidate, but is not included or linked.
