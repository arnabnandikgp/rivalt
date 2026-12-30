import PlaceReplace
import PackedReuse

namespace Program.PackedRemaining
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open PackedRule (terms codec claim opened)
open CollectSequence (bind)
variable {s t : SvmState} {p expected current reserved out : Ptr} {page : Raw} {j : Nat}

def Eligible (page : Raw) (j : Nat) (expected current reserved : Ptr) :=
  let start := terms page j
  word page (start+8) = expected ∧ expected.toNat+1 < 2^64 ∧ opened page j ∧
    word page start = current ∧ current ≠ 0 ∧ (claim page j).held ≤ reserved.toNat

theorem complete (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (idx : j < 16) (fmt : codec page j) :
    PlaceReplace.available (atOffset p (terms page j)) expected current reserved s = .ok out t ↔
      Eligible page j expected current reserved ∧
        out.toNat + (claim page j).held = reserved.toNat ∧ t = s := by
  have count := fmt.2.2.2.2.2
  have bound : terms page j+57 ≤ page.data.length := by unfold terms PackedRule.offset;omega
  have gen : loadU64 (atOffset p (terms page j)) 0 s = .ok (word page (terms page j)) s := by
    have rd : s.readU64 (atOffset p (terms page j)) = word page (terms page j) :=
      OwnerRead.wordAt im _ (by omega)
    rw [loadU64_ok_iff,UInt64.add_zero,rd];exact ⟨rfl,rfl⟩
  have rev : loadU64 (atOffset p (terms page j)) 8 s = .ok (word page (terms page j+8)) s := by
    have rd : s.readU64 (atOffset p (terms page j)+8) = word page (terms page j+8) :=
      PackedBytes.eight im _ 8 (by change terms page j+8+8 ≤ _;omega)
    rw [← rd];rfl
  have step (a : Ptr) : a ≠ 0xffffffffffffffff ↔ a.toNat+1 < 2^64 := by
    rw [← PlaceAdvance.can,bne_iff_ne]
  rw [PlaceReplace.available,bind gen,bind rev]
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,Bool.and_eq_true,beq_iff_eq,
    bne_iff_ne,step,RestingSlot.change,UInt64.toNat_zero,Nat.add_zero,Eligible]
  constructor
  · rintro ⟨u,⟨eq,hu⟩,old,v,load,z,⟨⟨⟨same,nz⟩,max⟩,hz⟩,le,amount,ht⟩
    subst u
    obtain ⟨valid,n,hv⟩ := (PackedAmount.decode im len idx fmt).mp load
    rw [n] at le amount
    rw [eq] at max
    exact ⟨⟨eq,max,valid,same,nz,le⟩,amount,ht.trans (hz.trans hv)⟩
  · rintro ⟨⟨eq,max,valid,same,nz,le⟩,amount,ht⟩
    have lim := reserved.toNat_lt
    let old := UInt64.ofNat (claim page j).held
    have n : old.toNat = (claim page j).held := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    rw [← eq] at max
    exact ⟨s,⟨eq,rfl⟩,old,s,(PackedAmount.decode im len idx fmt).mpr ⟨valid,n,rfl⟩,
      s,⟨⟨⟨same,nz⟩,max⟩,rfl⟩,by rw [n];exact le,by rw [n];exact amount,ht⟩

theorem selected {i id tail : Ptr} (im : BytesAt s p page.data)
    (len : page.data.length = 6349)
    (lookup : PackedPick.pick p i id false s = .ok tail s) :
    PlaceReplace.available tail expected current reserved s = .ok out t ↔
      Eligible page i.toNat expected current reserved ∧
        out.toNat + (claim page i.toNat).held = reserved.toNat ∧ t = s := by
  obtain ⟨loc,accepted,eq,_⟩ := (PackedTarget.pick im len).mp lookup
  dsimp only [PackedTarget.Accepted] at accepted
  split at accepted
  · have := accepted.2.2;contradiction
  · rw [eq]
    exact complete im len loc.2.1 accepted.1

theorem generation {i id tail : Ptr} (im : BytesAt s p page.data)
    (len : page.data.length = 6349)
    (lookup : PackedPick.pick p i id false s = .ok tail s)
    (ok : PlaceReplace.available tail expected current reserved s = .ok out t) :
    (OrderRule.Active page).testBit i.toNat = true ∧
      PackedRule.orderId page i.toNat = id ∧
      word page (terms page i.toNat) = current ∧ current ≠ 0 ∧
      out.toNat + (claim page i.toNat).held = reserved.toNat := by
  obtain ⟨name,_,live,_⟩ := PackedReuse.lookup im len lookup
  obtain ⟨⟨_,_,active,same,nz,_⟩,balance,_⟩ := (selected im len lookup).mp ok
  exact ⟨live.mp active.1,name,same,nz,balance⟩

end Program.PackedRemaining
