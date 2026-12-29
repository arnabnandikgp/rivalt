import BankTripleReceipt
import OwnerProfile
import BankWirePair

namespace Program.BankAttach
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

open BankTriple (owner margin)
abbrev market (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) :=
  BankTriple.target s p a b d

structure Request (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  input : BankTriple.Input s p a b d len r
  sizeIx : 8 ≤ len
  tag : (message s p [a,b,d] len).take 8 = OwnerErrors.ix
  size : d.dataLen.toNat = 83
  passive : d.isExecutable = 0
  space : 192 ≤ s.stackSp.toNat
  sorted : (Venue.Membership.slots (margin s p a b d)).Pairwise Venue.Membership.before
  service : ∀ t, OwnerThree.Checked s t p [a,b,d] len →
    r.derive (.market (OwnerAdmission.target (market s p a b d))) (byte (market s p a b d) 9) =
      Address.market t (marketAcc p [a,b,d]) (OwnerPair.program p [a,b,d] len)

variable (h : Request s p a b d len r)
include h

theorem link :
    OwnerAdmission.Linked s p [a,b,d] r (owner s p a b d) (margin s p a b d) (market s p a b d) := by
  have v := BankTriple.view h.input
  have full : wireLength s p [a,b,d] = len := h.input.wire.ixLenEq
  have ix := BankWirePair.take v.ix 8
  rw [h.tag] at ix
  have size : (market s p a b d).data.length = 83 := (length ..).trans h.size
  have passive : (market s p a b d).executable = false := by
    change (d.isExecutable != 0) = false
    rw [h.passive]
    rfl
  have above : s.stackSp.toNat ≤ (OwnerThree.second p [a,b,d]).toNat :=
    Nat.le_trans v.first.aboveM (Nat.le_trans (Nat.le_add_right _ _) v.apart)
  refine ⟨⟨?_,?_,rfl,ix,v.first.size,size,h.sorted,h.space,v.first.aboveM,
    above,v.first.margin,v.child⟩,v.owner,v.signed,v.first.writable,?_,
    v.first.key,v.first.info,v.info,passive,?_,?_⟩
  · rw [full]; exact h.input.wire
  · rw [full]; exact h.sizeIx
  · rw [pid,full]; exact v.first.clearing
  · rw [pid,full]; exact v.first.address
  · rw [pid,full]; exact h.service

theorem accepted :
    GovernProof.Success (Owner.entry p s) ↔ ∃ out,
    OwnerContract.Attached r (owner s p a b d) (margin s p a b d) (market s p a b d)
      ([owner s p a b d,out,market s p a b d],[]) := by
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨out,spec,_⟩ := OwnerAdmission.acceptedImage (link h) op
    exact ⟨out,spec⟩
  · rintro ⟨out,spec⟩
    obtain ⟨u,op,_⟩ := OwnerAdmission.commit (link h) spec
    exact ⟨u,op⟩

end Program.BankAttach
