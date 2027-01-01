import LaneCashJournal

namespace Program.LaneCashShift
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (value Fits Apart Stored)
open LaneCashBacking (Allocation space)
open LaneCashDebt (charge dust)
open LaneEndCredit (limit total)
variable {s t u v z : SvmState} {ctx ip l pool seq : Ptr}
    {a : Allocation} {d f : Nat}
open LaneCashJournal (Layout Reads book finish locate)

def funded (a : Allocation) (d f : Nat) :=
  total a.ledger ≤ limit ∧ charge d f ≤ a.ledger.active

structure Ready (t : SvmState) (ctx l pool : Ptr) (a : Allocation) (d f : Nat) : Prop where
  counter : (t.readU64 (l+68)).toNat = a.ledger.sequence
  principal : CollectPost.principal t pool (ctx+160) = a.pool + d
  residual : CollectPost.residual t pool (ctx+160) = a.surplus + dust d f
  revision : (t.readU64 (pool+80)).toNat = a.sequence

theorem enough (h : Reads s ctx l pool a d f) :
    CollectLedger.Enough s l (s.readU64 (ctx+144)).toNat ↔ funded a d f := by
  rw [CollectLedger.Enough,h.active,h.fees,h.allocated,h.debit,and_comm]
  rfl

theorem prepare (layout : Layout ctx l pool) (h : Reads s ctx l pool a d f)
    (x : CollectLedger.Shift s t l (charge d f)) : Ready t ctx l pool a d f := by
  obtain ⟨_,_,_,_,_⟩ := layout
  have same (q : Ptr) (fit : Fits q)
      (sep : q.toNat+16 ≤ l.toNat ∨ l.toNat+68 ≤ q.toNat) : value t q = value s q :=
    WideMemory.unchanged fit (fun j _ _ => x.keep j (by omega) (by omega))
  have word (q : Ptr) (fit : q.toNat+8 ≤ 2^64)
      (sep : q.toNat+8 ≤ l.toNat ∨ l.toNat+68 ≤ q.toNat) : t.readU64 q = s.readU64 q :=
    MemBytes.readU64_of_mem_eq fit (fun j _ _ => x.keep j (by omega) (by omega))
  have b : (ctx+208).toNat = ctx.toNat+208 := u64_add_ofNat_toNat_noWrap (k:=208) (by omega)
  have c : (ctx+224).toNat = ctx.toNat+224 := u64_add_ofNat_toNat_noWrap (k:=224) (by omega)
  have e : (pool+48).toNat = pool.toNat+48 := u64_add_ofNat_toNat_noWrap (k:=48) (by omega)
  have g : (pool+64).toNat = pool.toNat+64 := u64_add_ofNat_toNat_noWrap (k:=64) (by omega)
  have i : (pool+80).toNat = pool.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have k : (l+68).toNat = l.toNat+68 := u64_add_ofNat_toNat_noWrap (k:=68) (by omega)
  refine ⟨?_,?_,?_,?_⟩
  · rw [word _ (by omega) (by omega),h.counter]
  · rw [CollectPost.principal,UInt64.add_assoc,show (160:Ptr)+48 = 208 by decide,
      same _ (by unfold Fits;omega) (by omega),same _ (by unfold Fits;omega) (by omega),
      h.principal,h.principalIn]
  · rw [CollectPost.residual,UInt64.add_assoc,show (160:Ptr)+64 = 224 by decide,
      same _ (by unfold Fits;omega) (by omega),same _ (by unfold Fits;omega) (by omega),
      h.extra,h.extraIn]
  · rw [word _ (by omega) (by omega),h.revision]

theorem shift (layout : Layout ctx l pool) (h : Reads s ctx l pool a d f) (ok : funded a d f) :
    ∃ t, CollectLedger.move l (s.readU64 (ctx+144)) s = .ok () t ∧
      CollectLedger.Shift s t l (charge d f) ∧ Ready t ctx l pool a d f := by
  obtain ⟨t,run,out⟩ := CollectLedger.step (by have := layout.last;omega) ((enough h).mpr ok)
  rw [h.debit] at out
  exact ⟨t,run,out,prepare layout h out⟩

theorem refused (h : Reads s ctx l pool a d f) (bad : ¬ funded a d f) :
    book ctx l pool s = .err 6013 s := by
  have fail := CollectLedger.run s l (s.readU64 (ctx+144))
  rw [ite_eq_right (mt (enough h).mp bad)] at fail
  have get : loadU64 ctx 144 s = .ok (s.readU64 (ctx+144)) s := rfl
  rw [book,CollectSequence.bind get,CollectSequence.refused fail]

end Program.LaneCashShift
