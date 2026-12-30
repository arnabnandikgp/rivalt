import BankFundSpace

namespace Program.BankFundScope
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundSpace
abbrev atIndex (acc : Bool) : Nat := if acc then 7 else 6

abbrev openAt (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (acc : Bool) (b : UInt8) :=
  ObserveFundRecord.Open s w (accPtr p xs 0) (accPtr p xs 3)
    (accPtr p xs (atIndex acc)) (accPtr p xs 8) (OwnerPair.program p xs len) acc b

abbrev create (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (acc : Bool) :=
  Observe.createFund (accPtr p xs 0) (accPtr p xs 3) (accPtr p xs (atIndex acc)) (accPtr p xs 8)
    (OwnerPair.program p xs len) acc

structure Invoked (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (acc : Bool) : Prop where
  frame : Call s w (accPtr p xs 0) (accPtr p xs (atIndex acc)) (ObserveFundRecord.space acc)
  depth : w.stackSp.toNat+424 = s.stackSp.toNat
  time : w.unixTimestamp = s.unixTimestamp

/- Only the payer balance and the active allocation window are writable.
This statement also applies to a prefix followed by a refused call. -/
theorem saved (inv : Invoked s w p xs acc)
    (room : Slot p xs (atIndex acc))
    (sep : (AccountView.keyPtr (accPtr p xs 3)).toNat+32 ≤
      (AccountView.dataPtr (accPtr p xs (atIndex acc))).toNat)
    (ok : ObserveFundRecord.save (accPtr p xs (atIndex acc)) (accPtr p xs 3) b acc w = .ok () t) :
    Invoked s t p xs acc := by
  have stop := room.pad
  have endAt := (accPtr p xs (atIndex acc+1)).toNat_lt
  have data := room.data
  obtain ⟨sp,rent,quiet,keep⟩ := store ok (by omega) sep
  have clock : t.unixTimestamp = w.unixTimestamp := congrArg Prod.fst quiet
  have logs : t.logs = w.logs := congrArg (fun v => v.2.2.1) quiet
  refine ⟨⟨sp ▸ inv.frame.stack,?_,rent.trans inv.frame.schedule,logs.trans inv.frame.logs⟩,
    by rw [sp,inv.depth], clock.trans inv.time⟩
  intro addr above outside
  have far := outside.2
  unfold inSpanNat at far
  rw [room.owner] at far
  have min := ObserveFundRecord.room acc
  exact (keep addr (by unfold inSpanNat;omega)).trans (inv.frame.keep addr above outside)

theorem parts (ok : create p xs len acc s = .ok () t) :
    ∃ u, Create.fresh (accPtr p xs 0) (accPtr p xs (atIndex acc)) (accPtr p xs 8) s = .ok () u ∧
      ∃ b v w,
        Create.find (accPtr p xs (atIndex acc)) (OwnerPair.program p xs len) (ObserveFundRecord.buf u) 2
          (ObserveFundRecord.args u (accPtr p xs 3) acc) = .ok b v ∧
        Create.invoke (accPtr p xs 0) (accPtr p xs (atIndex acc)) (accPtr p xs 8)
          (OwnerPair.program p xs len) (ObserveFundRecord.space acc) (ObserveFundRecord.buf u) v = .ok () w ∧
        ObserveFundRecord.save (accPtr p xs (atIndex acc)) (accPtr p xs 3) b acc w = .ok () t := by
  rw [create,ObserveFundRecord.parts,bind_ok_iff,OwnerContext.one] at ok
  simp only [bind_ok_iff,ObserveFundRecord.setupStep,pure_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,first,_,_,⟨b,v,found,rfl,rfl⟩,w,call,last⟩ := ok
  exact ⟨u,first,b,_,w,found,call,last⟩

theorem fresh (ok : Create.fresh g d q s = .ok () t) :
    s.mem d = ABI.nonDupMarker ∧ s.readU64 (d+ABI.accLamportsOffset) = 0 ∧ t = s := by
  simp only [Create.fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff,
    requireWritable_ok_iff,CPI.checkSystemProg,requireKeyEq_ok_iff,Owner.check,require_ok_iff,
    AccountView.isExecutable,AccountView.lamports,AccountView.dataLen,loadU64,pure_ok_iff,
    rawLoadU64,rawLoadU8,SvmStep.ok.injEq,beq_iff_eq] at ok
  grind

theorem opened (ok : create p xs len acc s = .ok () t) :
    ∃ b w, openAt s w p xs len acc b ∧
      ObserveFundRecord.save (accPtr p xs (atIndex acc)) (accPtr p xs 3) b acc w = .ok () t := by
  obtain ⟨u,first,b,v,w,found,call,last⟩ := parts ok
  have eq := (fresh first).2.2
  subst u
  exact ⟨b,w,⟨first,v,found,call⟩,last⟩

end Program.BankFundScope
