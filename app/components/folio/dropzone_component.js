//= require folio/add_params_to_url

window.Folio.Stimulus.register('f-dropzone', class extends window.Stimulus.Controller {
  static values = {
    records: Array,
    dict: Object,
    fileType: String,
    fileHumanType: String,
    destroyUrl: { type: String, default: '' },
    indexUrl: { type: String, default: '' },
    maxFileSize: { type: Number, default: 0 },
    persistedFileCount: Number,
    pendingFileCount: { type: Number, default: 0 },
    attachToDocument: { type: Boolean, default: true }
  }

  static targets = ['trigger', 'previews', 'previewTemplate']

  connect () {
    this.disconnected = false

    this.element.classList.add('dropzone')

    this.dropzone = window.Folio.S3Upload.createDropzone({
      element: this.attachToDocumentValue ? document.body : this.element,
      fileType: this.fileTypeValue,
      fileHumanType: this.fileHumanTypeValue,
      dontRemoveFileOnSuccess: true,
      maxFilesize: this.maxFileSizeValue,
      onStart: () => { this.onCountChange() },
      onSuccess: () => { this.onCountChange() },
      onFailure: (s3Path, message) => {
        // A failure reported by the server comes without a message,
        // S3Upload has already shown its errors.
        if (message) window.alert(`${this.dictValue.upload_failure}\n${message}`)
      },
      dropzoneOptions: {
        ...this.dictValue,
        clickable: this.triggerTarget,
        createImageThumbnails: this.fileHumanTypeValue === 'image',
        previewsContainer: this.previewsTarget,
        previewTemplate: this.previewTemplateTarget.innerHTML
      }
    })

    this.dropzone.on('removedfile', (file) => { this.removedFile(file) })

    this.recordsValue.forEach((record) => {
      this.addSerializedRecord(record)
    })

    if (this.indexUrlValue) {
      this.fetchIndex()
    }
  }

  disconnect () {
    this.disconnected = true
    this.element.classList.remove('dropzone')

    if (this.dropzone) {
      window.Folio.S3Upload.destroyDropzone(this.dropzone)
      delete this.dropzone
    }
  }

  removedFile (file) {
    if (this.disconnected) return

    this.onCountChange()
    if (!this.destroyUrlValue) return

    if (file.status !== 'error' && file.id) {
      const url = this.destroyUrlValue.replace('ID', file.id)
      window.Folio.Api.apiDelete(url)
    }
  }

  onCountChange () {
    let persistedFiles = []
    let pendingFiles = []

    if (this.dropzone && this.dropzone.files) {
      this.dropzone.files.forEach((file) => {
        if (file.id) {
          persistedFiles.push(file)
        } else {
          pendingFiles.push(file)
        }
      })
    }

    this.persistedFileCountValue = persistedFiles.length
    this.pendingFileCountValue = pendingFiles.length

    this.dispatch('persistedFileCountChange', { detail: { files: persistedFiles, count: persistedFiles.length } })
    this.dispatch('pendingFileCountChange', { detail: { files: pendingFiles, count: pendingFiles.length } })
  }

  addSerializedRecord (record) {
    const file = {
      id: record.id,
      name: record.file_name,
      size: record.file_size
    }

    this.dropzone.files.push(file)
    this.dropzone.emit('addedfile', file)

    if (record.thumb) {
      this.dropzone.emit('thumbnail', file, record.thumb)
    }

    this.dropzone.emit('complete', file)
  }

  fetchIndex () {
    const url = window.Folio.addParamsToUrl(this.indexUrlValue, { type: this.fileTypeValue })

    window.Folio.Api.apiGet(url).then((res) => {
      res.forEach((record) => {
        this.addSerializedRecord(record)
      })
    })
  }
})
