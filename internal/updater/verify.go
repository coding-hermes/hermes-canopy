package updater

import (
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
)

// VerifySignature verifies a release signature over the raw SHA-256 digest.
// For compatibility with early release tooling it also accepts a signature
// over the lowercase hexadecimal digest.
func VerifySignature(publicKey ed25519.PublicKey, digest, signature []byte) bool {
	if len(publicKey) != ed25519.PublicKeySize || len(signature) != ed25519.SignatureSize || len(digest) != sha256.Size {
		return false
	}
	if ed25519.Verify(publicKey, digest, signature) {
		return true
	}
	return ed25519.Verify(publicKey, []byte(hex.EncodeToString(digest)), signature)
}

// VerifySHA256Signature verifies a signature against a hexadecimal SHA-256
// value as found in release metadata.
func VerifySHA256Signature(publicKey ed25519.PublicKey, sha256Hex string, signature []byte) bool {
	if len(sha256Hex) != sha256.Size*2 {
		return false
	}
	digest, err := hex.DecodeString(sha256Hex)
	return err == nil && VerifySignature(publicKey, digest, signature)
}

// ErrUnsignedManifest is returned when a manifest with an empty
// manifest_signature is verified without an explicit AllowUnsigned opt-in.
// Published stable manifests are always signed, so an unsigned fetched
// manifest is a contract violation, not an "up to date" answer (REL-SIG-01).
var ErrUnsignedManifest = errors.New("updater: manifest_signature is required for a signed manifest")

// ManifestVerifyOptions controls leniency in manifest signature verification.
type ManifestVerifyOptions struct {
	// AllowUnsigned preserves the historical behavior of accepting a manifest
	// with an empty manifest_signature (local/test manifests). It is an
	// explicit opt-in: the default is strict and rejects unsigned manifests
	// with ErrUnsignedManifest. When a signature IS present it is fully
	// verified regardless of this flag.
	AllowUnsigned bool
}

// VerifyManifestSignature verifies the signature over the SHA-256 of the
// canonical JSON manifest with manifest_signature omitted. An empty signature
// is rejected with ErrUnsignedManifest; callers that deliberately verify
// unsigned local/test manifests must opt in through
// VerifyManifestSignatureWithOptions with ManifestVerifyOptions{AllowUnsigned:
// true}. When a signature is present, a public key and a valid signature are
// mandatory.
func VerifyManifestSignature(publicKey ed25519.PublicKey, manifest ReleaseManifest) error {
	return VerifyManifestSignatureWithOptions(publicKey, manifest, ManifestVerifyOptions{})
}

// VerifyManifestSignatureWithOptions is VerifyManifestSignature with an
// explicit leniency option (see ManifestVerifyOptions).
func VerifyManifestSignatureWithOptions(publicKey ed25519.PublicKey, manifest ReleaseManifest, opts ManifestVerifyOptions) error {
	if len(manifest.ManifestSignature) == 0 {
		if !opts.AllowUnsigned {
			return ErrUnsignedManifest
		}
		return nil
	}
	if len(publicKey) != ed25519.PublicKeySize {
		return errors.New("updater: manifest signature present but no Ed25519 public key configured")
	}
	signature := append([]byte(nil), manifest.ManifestSignature...)
	manifest.ManifestSignature = nil
	canonical, err := json.Marshal(manifest)
	if err != nil {
		return fmt.Errorf("updater: canonicalize manifest: %w", err)
	}
	digest := sha256.Sum256(canonical)
	if !VerifySignature(publicKey, digest[:], signature) {
		return ErrInvalidSignature
	}
	return nil
}
