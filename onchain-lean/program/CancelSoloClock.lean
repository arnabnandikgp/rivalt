import CancelSoloLaunch

namespace Program.CancelSoloClock
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementContext (base Pointers)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i : Ptr} {m n : Nat} {corrected packed : Bool}

open CollectSequence (bind refused)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load target)
open CancelWalkBank (Tail)
open CancelPriorSetup (staged setup)
open CancelClockLookup (depth)
open CollectView (View)
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before finish)
open CancelClockLookup (order addr)
open IndividualRead (terms Codec)
open PackedBytes (atOffset)
open RestingBalance (opened)


open CancelSoloRule (Request Eligible)
open CancelSoloLaunch (Ready Service)
open CancelFinishBranch (assess required)
open PlacementMemberKeep (Local)
open CancelIsolatedSelection (Chosen)
variable {supply : RiskWire.Keys} {dom pid first num clock : Ptr}

structure Stored (z : SvmState) (ctx dom pid : Ptr) (e : Governance.Env) : Prop where
  address : z.readU64 ctx = pid
  account : z.readU64 (ctx+8) = dom
  clock : ObserveTime.Values z (ctx+40) e.clock

theorem stagedAt (room : 424 ≤ s.stackSp.toNat) (cap : s.stackSp.toNat ≤ 0x400000000)
    (level : s.stackSp.toNat ≤ clock.toNat) (fit : clock.toNat+40 ≤ 2^64)
    (rd : ObserveTime.Values s clock e.clock) :
    Stored (staged s dom pid first num clock i) (base s) dom pid e := by
  have top : (base s).toNat+424 = s.stackSp.toNat :=
    (CancelPriorSetup.frame (i:=i) (dom:=dom) (pid:=pid) (first:=first) (num:=num)
      room cap level fit).1.level
  have saved := PlacementCrossSetup.stored {s with stackSp := base s} dom pid first num
    (ctx:=base s) (clock:=clock) (by omega) (by omega) fit
  have a : (base s+8).toNat = (base s).toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have b : (base s+32).toNat = (base s).toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have c : (base s+40).toNat = (base s).toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have d : (base s+72).toNat = (base s).toNat+72 := u64_add_ofNat_toNat_noWrap (k:=72) (by omega)
  unfold staged
  refine ⟨?_,?_,?_,?_⟩
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact saved.words.program
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact saved.words.account
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),saved.height]
    exact rd.slot
  · rw [show base s+40+32 = base s+72 by rw [UInt64.add_assoc];rfl,
      MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),saved.now]
    exact rd.now

theorem later (h : Stored s ctx dom pid e) (pre : s.stackSp = ctx)
    (cap : ctx.toNat+424 ≤ 0x400000000) (step : Local s t ctx n) :
    Stored t ctx dom pid e := by
  have a : (ctx+8).toNat = ctx.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have b : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have l := congrArg UInt64.toNat pre
  refine ⟨Eq.trans ?_ h.address,Eq.trans ?_ h.account,h.clock.preserved (by omega) ?_⟩
  · exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => step.keep j (by omega) (.inl (by omega)))
  · exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => step.keep j (by omega) (.inl (by omega)))
  · intro j ge lt
    exact step.keep j (by omega) (.inl (by omega))

theorem selected (got : Reached s t u p len height tail xs e packed)
    (sel : Selected s u v p xs e i) (room : 808 ≤ v.stackSp.toNat)
    (step : Local (state v u p len xs i) z (base v) n) :
    Stored z (base v) (accPtr p xs 1) (OwnerPair.program p xs len) e := by
  have rd := got.fixed.lookup.clock
  have time := rd.value.preserved rd.fit (t:=v)
    (fun j ge _ => sel.frame.keep j (by rw [rd.level];exact ge))
  have first := rd.frame.level
  have next := sel.frame.level
  have low : s.stackSp.toNat ≤ 0x400000000 := got.fixed.bank.input.low
  have bank := CancelPriorBank.bank got sel room
  exact later (stagedAt (s:=v) (by omega) (by omega) (by rw [← rd.level];omega) rd.fit time)
    rfl bank.limit step

end Program.CancelSoloClock
