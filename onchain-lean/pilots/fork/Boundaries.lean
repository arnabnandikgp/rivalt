import LeanSVM.Verify.FourSeedTable
import LeanSVM.Verify.CheckedTransfer
import LeanSVM.Verify.ReplyCheck

/-! Conditional results at the two calls. Proving the complete caller
would also require deriving the hypotheses from its successful execution. -/
set_option autoImplicit false
namespace Pilot.Boundaries
open LeanSVM LeanSVM.Verify

private theorem offset (b n : Ptr) (fit : b.toNat + n.toNat < 2 ^ 64) :
    (b + n).toNat = b.toNat + n.toNat := by
  rw [UInt64.toNat_add, Nat.mod_eq_of_lt fit]

private theorem nonzero {p : Ptr} (pos : 0 < p.toNat) : p ≠ 0 := by
  intro eq
  rw [eq] at pos
  exact Nat.lt_irrefl 0 pos

/-- The producer comparison and all 166 bytes in Quotes.confirm. The caller
passes its expected bytes in a distinct, higher input region. -/
theorem quote {s t v u : SvmState} {buf leg maker : Ptr} {accept : Bool}
    (room : buf.toNat + 392 ≤ leg.toNat) (fits : leg.toNat + 174 ≤ 2 ^ 64)
    (size : s.returnData.length < 2 ^ 64) (keySize : s.returnDataProgramId.length = 32)
    (get : sysGetReturnData (buf + 184) 166 (buf + 352) s = .ok 166 t)
    (key : pubkeyEq (buf + 352) maker t = .ok accept v)
    (cmp : sysMemcmp (buf + 184) (leg + 8) 166 (buf + 384) v = .ok () u) :
    (accept = true ∧ u.readU32 (buf + 384) = 0) ↔
      (s.returnDataProgramId = t.readBytes maker 32 ∧ s.returnData = s.readBytes (leg + 8) 166) := by
  have body : (buf + 184).toNat = buf.toNat + 184 := offset _ _ (by change buf.toNat + 184 < _; omega)
  have prod : (buf + 352).toNat = buf.toNat + 352 := offset _ _ (by change buf.toNat + 352 < _; omega)
  have echo : (leg + 8).toNat = leg.toNat + 8 := offset _ _ (by change leg.toNat + 8 < _; omega)
  obtain ⟨rfl, valid⟩ := ReplyCheck.producer key
  rw [valid, ← pad32_eq_self keySize]
  refine ReplyCheck.checked _ get cmp size (by decide) ?_ ?_ (.inl ?_) ?_ ?_ ?_ ?_
  · exact nonzero (by omega)
  · exact nonzero (by omega)
  · change (buf + 184).toNat + 166 ≤ _
    omega
  · change (buf + 184).toNat + 166 ≤ _
    omega
  · omega
  · change (leg + 8).toNat + 166 ≤ _
    omega
  · intro x lo _
    exact ⟨.inr (by change (buf + 184).toNat + 166 ≤ _; omega), .inr (by omega)⟩

open FourSeedTable

def vaultSeeds (s : SvmState) (domain : Ptr) : List UInt8 :=
  "vault_auth".toUTF8.data.toList ++ (memReadBytes s.mem (domain + 10) 2 ++
    ([0, 0] ++ memReadBytes s.mem (domain + 77) 1))

/-- The four slices in Custody.pay use the original domain and bump. Account
identity and slice contents are hypotheses at the point of the invocation. -/
theorem vault {s u : SvmState} {buf domain key : Ptr} {program : List UInt8}
    (room : buf.toNat + 440 ≤ 2 ^ 64) (input : domain.toNat + 82 ≤ 2 ^ 64)
    (keep : ∀ i : Nat, i < 10 →
      u.readU64 (buf + 360 + UInt64.ofNat (8 * i)) =
        (staged s (buf + 360) (buf + 344) 10 (domain + 10) 2
          (buf + 344 + 10) 2 (domain + 77) 1).readU64 (buf + 360 + UInt64.ofNat (8 * i)))
    (tag : memReadBytes u.mem (buf + 344) 10 = "vault_auth".toUTF8.data.toList)
    (zeros : memReadBytes u.mem (buf + 344 + 10) 2 = [0, 0])
    (size : program.length = 32)
    (authority : pdaDerive (vaultSeeds u domain) program = memReadBytes u.mem key 32)
    (validAddress : Ed25519.isOffCurveBytes (pdaDerive (vaultSeeds u domain) program) = true) :
    cpiSignedBySeeds u.mem program key (buf + 360 + 64) 1 = true := by
  have base : (buf + 360).toNat = buf.toNat + 360 := offset _ _ (by change buf.toNat + 360 < _; omega)
  have descriptor : (buf + 360 + 64).toNat = (buf + 360).toNat + 64 :=
    offset _ _ (by change (buf + 360).toNat + 64 < _; omega)
  have a : (buf + 344).toNat = buf.toNat + 344 := offset _ _ (by change buf.toNat + 344 < _; omega)
  have b : (domain + 10).toNat = domain.toNat + 10 := offset _ _ (by change domain.toNat + 10 < _; omega)
  have c : (buf + 344 + 10).toNat = (buf + 344).toNat + 10 :=
    offset _ _ (by change (buf + 344).toNat + 10 < _; omega)
  have d : (domain + 77).toNat = domain.toNat + 77 := offset _ _ (by change domain.toNat + 77 < _; omega)
  refine FourSeedTable.signed (by omega) (nonzero (by omega)) (nonzero (by omega)) ⟨by decide, fun _ => nonzero (by omega)⟩
    ⟨by decide, fun _ => nonzero (by omega)⟩ ⟨by decide, fun _ => nonzero (by omega)⟩ ⟨by decide, fun _ => nonzero (by omega)⟩
    keep ?_ size authority validAddress
  simp only [payload, List.append_nil, vaultSeeds,
    show (10 : UInt64).toNat = 10 from rfl, show (2 : UInt64).toNat = 2 from rfl, tag, zeros]
  rfl

end Pilot.Boundaries

#eval LeanSVM.Verify.Hygiene.auditNamespace "Pilot.Boundaries."
