import PackedAmount

namespace Program.PackedDecoded
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row Active)
open PackedRule (valid indices claims explains indexed reconciled)
open CollectSequence (bind)
open PackedRead (scan active)
open OwnerRead (wordAt)
open PackedScan (Rows End)
variable {s t : SvmState} {p pos : Ptr} {ma ip page : Raw} {other : Row}
    {rt : StartRule.Runtime} {number : UInt8}

variable (im : BytesAt s p page.data) (len : page.data.length = 6349)
include im len

theorem rows : Rows s p page := by
  intro i idx v t
  rw [active,PackedBytes.base,bind_ok_iff]
  constructor
  · rintro ⟨q,u,f,op⟩
    obtain ⟨ok,rfl,rfl⟩ := (PackedFields.fields im len idx).mp f
    obtain ⟨⟨⟩,w,who,last⟩ := (bind_ok_iff ..).mp op
    obtain ⟨belongs,rfl⟩ := (PackedId.identity im len idx rfl).mp who
    obtain ⟨state,amount,rfl⟩ := (PackedAmount.decode im len idx ok).mp last
    exact ⟨⟨ok,belongs,state⟩,amount,rfl⟩
  · rintro ⟨⟨ok,who,state⟩,amount,rfl⟩
    exact ⟨_,_,(PackedFields.fields im len idx).mpr ⟨ok,rfl,rfl⟩,
      (bind_ok_iff ..).mpr ⟨(),_,(PackedId.identity im len idx rfl).mpr ⟨who,rfl⟩,
        (PackedAmount.decode im len idx ok).mpr ⟨state,amount,rfl⟩⟩⟩

def check (p pos : Ptr) : SolanaM Unit := do
  scan p pos (← loadU16 p 107).toUInt64 16 0 0

theorem complete (position : BytesAt s pos ip.data) (size : ip.data.length = 157) :
    check p pos s = .ok () t ↔ (∀ j ∈ indices page, valid page j) ∧
      explains ip (claims page) ∧ t = s := by
  have endAt : End s pos ip :=
    ⟨read32 position 145 (by omega),wordAt position 137 (by omega)⟩
  have bits : (s.readU16 (p+107)).toUInt64.toNat = Active page := by
    rw [UInt16.toNat_toUInt64];exact OwnerRead.read16 im 107 (by omega)
  have mask : loadU16 p 107 s = .ok (s.readU16 (p+107)) s := rfl
  rw [check,bind mask]
  exact PackedScan.complete (rows im len) endAt bits

theorem sibling (position : BytesAt s pos ip.data) (size : ip.data.length = 157)
    (eq : page = other.raw) (cert : indexed rt ma ip page number) :
    check p pos s = .ok () t ↔ reconciled rt ma ip number [other] = true ∧ t = s := by
  rw [complete im len position size,PackedObligation.sibling,← eq,and_iff_right cert]
  exact and_assoc.symm

end Program.PackedDecoded
