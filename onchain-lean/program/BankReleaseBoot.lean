import BankReleaseAllocate

namespace Program.BankReleaseBoot
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission BankReleaseAuthority

open BankReleasePrefix
open BankWithdrawalTable (segment)
open BankWithdrawalSlot
variable {m : Nat} {ctx count cursor : Ptr}

open BankReleaseWitness BankReleaseAllocate

structure Services (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) : Prop extends Profile s p xs len e keys where
  data : BankAlias.Distinct keys xs.length → Data xs
  space : 1032 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  top : s.stackSp.toNat ≤ STACK_MEM_HI.toNat
  slot : s.slot.toNat = e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time

structure Started (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (len ctx : Ptr) (e : Governance.Env) : Prop where
  frame : Frame s t 1032
  level : t.stackSp = ctx
  pointers : Pointers t ctx (layout p xs len)
  view : CollectView.View t ctx (witnesses s p xs) []
  time : ObserveTime.Values t (ctx+40) e.clock
  empty : CollectReset.Empty t ctx
  cursor : t.readU64 (ctx+152) = accPtr p xs 7

theorem booted (step : AccountView.nextCursor b.ledger (prepare t b) = .ok cursor (prepare t b))
    (op : Collect.start (base t) cursor (count-7) (prepare t b) = .ok () u) :
    boot b count t = .ok (base t) u := by
  rw [boot,CollectSequence.bind (allocated t b),CollectSequence.bind step,CollectSequence.bind op]
  rfl

theorem clock (f : Frame s t used) (slot : s.slot.toNat = e.clock.slot)
    (now : s.unixTimestamp.toBitVec.toInt = e.clock.time) :
    t.slot.toNat = e.clock.slot ∧ t.unixTimestamp.toBitVec.toInt = e.clock.time := by
  have key : t.slot = s.slot := congrArg Prod.fst (congrArg Prod.snd f.trace)
  have time : t.unixTimestamp = s.unixTimestamp := congrArg Prod.fst f.trace
  rw [key,time];exact ⟨slot,now⟩

variable (c : Services s p xs len e keys) (ready : Ready s p xs len e keys)
include c ready

theorem started (f : Frame s t 600) :
    ∃ u, boot (layout p xs len) (UInt64.ofNat xs.length) t = .ok (base t) u ∧
      Started s u p xs len (base t) e := by
  obtain ⟨cnt,_,distinct,_⟩ := ready
  have level := f.level
  have room := c.space
  have low := Nat.le_trans c.top (by decide : STACK_MEM_HI.toNat ≤ 0x400000000)
  have align := c.aligned
  have place := position (s := t) (by omega)
  have cap := length (s := s) (p := p) (xs := xs)
  have width : (UInt64.ofNat xs.length).toNat = xs.length := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt c.wire.wire.lenLt64]
  have count : (UInt64.ofNat xs.length-7).toNat = (witnesses s p xs).length := by
    have seven : (7:Ptr).toNat = 7 := rfl
    rw [UInt64.toNat_sub_of_le _ 7 (UInt64.le_iff_toNat_le.mpr (by omega)),seven,width,cap]
  let z := layout p xs len
  have g := compose f (pointers z (s := t) (by omega)).2
  have tab : CollectTable.Table (prepare t z) (accPtr p xs 7) (witnesses s p xs) :=
    table c.wire ((BankAlias.distinct c.canonical).mpr distinct) (c.data distinct) g (by decide) (by omega)
  have step : AccountView.nextCursor z.ledger (prepare t z) = .ok (accPtr p xs 7) (prepare t z) :=
    BankWithdrawalCursor.next (i := 6) c.wire g (by omega)
  obtain ⟨slot,time⟩ := clock (e := e) g c.slot c.now
  obtain ⟨u,run,init,cursor⟩ := CollectStart.start (ctx := base t) (c := e.clock) tab count
    (BankReleaseWitness.unique c.canonical distinct (c.data distinct) cnt.1) (by omega)
    (by exact Nat.le_refl _) (by omega) (by omega) slot time
  obtain ⟨ptr,fr⟩ := later init (by omega)
  exact ⟨u,booted step run,compose f fr,init.level,ptr,init.view,init.time,init.empty,cursor⟩

theorem opened :
    ∃ ctx t, ReleaseRoute.start (layout p xs len) (UInt64.ofNat xs.length) s = .ok ctx t ∧
      Started s t p xs len ctx e := by
  obtain ⟨⟨u,auth,frame⟩,_⟩ := boundary c.toProfile ready
  obtain ⟨t,booted,start⟩ := started c ready frame
  exact ⟨_,t,by rw [startup,CollectSequence.bind auth];exact booted,start⟩

end Program.BankReleaseBoot
