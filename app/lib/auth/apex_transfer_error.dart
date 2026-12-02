enum ApexTransferErrorCode {
  fileTooLarge,
  invalidFileName,
  fileUnavailable,
  sessionExpired,
  accountChanged,
  projectUnavailable,
  notConfigured,
  transportFailed,
  invalidAcknowledgement,
  certificateFailed,
  signInCancelled,
}

class ApexTransferException implements Exception {
  const ApexTransferException(this.code);
  final ApexTransferErrorCode code;

  @override
  String toString() => 'ApexTransferException(${code.name})';
}
