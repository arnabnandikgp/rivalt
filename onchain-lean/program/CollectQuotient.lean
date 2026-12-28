import CollectDigits

namespace Program.CollectQuotient
open LeanSVM CollectDigits

/-! The last remainder determines whether the whole-atom debit
must be rounded up. Keep the fit check on that last addition separate. -/
def divide (hi lo d : UInt64) : UInt64 × UInt64 :=
  let a := extend hi (lo >>> 48)
  let b := extend (a % d) ((lo >>> 32) &&& 65535)
  let c := extend (b % d) ((lo >>> 16) &&& 65535)
  let e := extend (c % d) (lo &&& 65535)
  (extend (extend (extend (a/d) (b/d)) (c/d)) (e/d), e % d)

theorem digits (hi lo d : UInt64) (h : hi.toNat < d.toNat) (m : d.toNat ≤ 10^12) :
    ((divide hi lo d).1.toNat,(divide hi lo d).2.toNat) =
      CollectProof.longDivision hi.toNat lo.toNat d.toNat := by
  let a := extend hi (lo >>> 48)
  let b := extend (a % d) ((lo >>> 32) &&& 65535)
  let c := extend (b % d) ((lo >>> 16) &&& 65535)
  let e := extend (c % d) (lo &&& 65535)
  have pos : 0 < d.toNat := by omega
  have x : (lo >>> 48).toNat < 65536 := by rw [top];have := lo.toNat_lt;omega
  have ha : a.toNat = hi.toNat*65536+lo.toNat/2^48 := by
    unfold a
    rw [bounded _ _ (by omega) x,top]
  have qa := small a d (by rw [← top] at ha;omega)
  obtain ⟨hb,wb⟩ := next a d ((lo >>> 32) &&& 65535) pos m (by rw [second];omega)
  obtain ⟨hc,wc⟩ := next b d ((lo >>> 16) &&& 65535) pos m (by rw [third];omega)
  obtain ⟨he,we⟩ := next c d (lo &&& 65535) pos m (by rw [low];omega)
  have qb := small b d wb
  have qc := small c d wc
  have qe := small e d we
  have ab := bounded _ _ (by omega : (a/d).toNat < 2^48) qb
  have abc := bounded _ _ (by omega : (extend (a/d) (b/d)).toNat < 2^48) qc
  have abce := bounded _ _ (by omega : (extend (extend (a/d) (b/d)) (c/d)).toNat < 2^48) qe
  change ((extend (extend (extend (a/d) (b/d)) (c/d)) (e/d)).toNat,(e%d).toNat) = _
  change b.toNat = _ at hb
  change c.toNat = _ at hc
  change e.toNat = _ at he
  rw [abce,abc,ab,UInt64.toNat_div,UInt64.toNat_div,UInt64.toNat_div,UInt64.toNat_div,
    UInt64.toNat_mod,he,hc,hb,ha,second,third,low]
  rfl

theorem exactWords (hi lo d : UInt64) (h : hi.toNat < d.toNat) (m : d.toNat ≤ 10^12) :
    ((divide hi lo d).1.toNat,(divide hi lo d).2.toNat) =
      (WideValue.join lo hi / d.toNat, WideValue.join lo hi % d.toNat) := by
  rw [digits _ _ _ h m,CollectProof.exactDivision _ _ _ h lo.toNat_lt m,
    WideValue.join,Nat.mul_comm hi.toNat,Nat.add_comm lo.toNat]

end Program.CollectQuotient
