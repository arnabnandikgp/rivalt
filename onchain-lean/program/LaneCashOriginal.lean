import LaneCashOpen

namespace Program.LaneCashOriginal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (terms current)
open LaneCashHost (clearing)
open Governance (Env)
open CollectSequence (bind refused)
open LaneCashEvents (first)
open LaneCashSample (amountWord)
open LaneCashChain (Services)
open LaneCashAccounted (RequestAt)
open BankWithdrawalTable (tailRows)
open BankWithdrawalLayout (zone)
open GovernInput (Frame)
open BankTable (records)
open LaneCashAllocate (base start)
open BankWire (message)
open LaneCashSerial (fixedRows Input table Started)
open LaneCashSerialInput (data)
open LaneCashBankResult (Matches)
open LaneCashCurrent (Front agreement)
open LaneCashOpen (run beginRun body fields revisionCheck rejected noCapacity stale)
variable {s t z : SvmState} {e : Env} {msg : Bytes} {rt : LaneCashHost.Runtime} {p len : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {used : Nat} {h : Input s p len xs keys}
    {loc : Venue.Tick.Location}

def Available (h : Input s p len xs keys) (rt : LaneCashHost.Runtime)
    (t : SvmState) (used : Nat) :=
  ∀ z, beginRun p len xs t = .ok (base t) z →
    Started s z p len (base t) xs keys rt.venue used h →
    Services (zone (table h) keys) z (base t) (data p xs 3) (data p xs 5)
      (data p xs 4) (data p xs 6) (data p xs 8) (amountWord (message s p xs len)) (data p xs 7)
      (fixedRows s p xs) (tailRows s p xs) rt.venue (terms (message s p xs len))

structure Context (h : Input s p len xs keys) (rt : LaneCashHost.Runtime)
    (t : SvmState) (used : Nat) : Prop where
  frame : Frame s t used
  space : 3416 < t.stackSp.toNat
  aligned : t.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = rt.venue.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = rt.venue.clock.time
  checked : Front (clearing rt) (fixedRows s p xs) (message s p xs len)
  calls : xs.length ≤ 73 → current (fixedRows s p xs) (terms (message s p xs len)) = true →
    Available h rt t used

theorem pass (pre : Context h rt t used) (cap : xs.length ≤ 73)
    (fresh : current (fixedRows s p xs) (terms (message s p xs len)) = true) :
    ∃ z, beginRun p len xs t = .ok (base t) z ∧
    Matches s p len xs rt (records s p xs) (body p xs (base t) 0 z) := by
  have space := pre.space
  have align := pre.aligned
  obtain ⟨z,op,init⟩ := LaneCashBoot.started (e:=rt.venue) h pre.frame (by omega)
    align cap pre.slot pre.now
  have start := LaneCashAllocate.position (s:=t) (by omega)
  have level := init.level
  have ok := (agreement pre.checked).trans fresh
  have loc := (fields pre.checked).2.2.2
  obtain ⟨chain,more,msg⟩ := LaneCashSerialInput.inputs init ok loc (by rw [level];omega)
    (by rw [level];omega)
  have request : RequestAt rt (fixedRows s p xs) (tailRows s p xs) (message s p xs len) :=
    ⟨ok,LaneCashSerial.separateRows h cap⟩
  have clock := (BankReleaseBoot.clock (e:=rt.venue) init.frame pre.slot pre.now).1
  exact ⟨z,op,LaneCashBankResult.body init
    (LaneCashBodyResult.decision chain msg more request clock (pre.calls cap fresh z op init))⟩

theorem decision (pre : Context h rt t used) :
    Matches s p len xs rt (records s p xs) (run p len xs t) := by
  have first := LaneCashWitnesses.original h pre.frame
  rw [LaneCashOpen.parts]
  by_cases cap : xs.length ≤ 73
  · rw [ite_eq_left cap] at first
    rw [bind first]
    have check := revisionCheck h pre.frame pre.checked
    cases fresh : current (fixedRows s p xs) (terms (message s p xs len)) with
    | true =>
      rw [ite_eq_left fresh] at check
      obtain ⟨z,op,matchStep⟩ := pass pre cap fresh
      rw [bind check,bind op]
      exact matchStep
    | false =>
      rw [ite_eq_right (Bool.eq_false_iff.mp fresh)] at check
      rw [refused check]
      exact rejected h.enough pre.frame.trace (stale fresh) _
  · rw [ite_eq_right cap] at first
    rw [refused first]
    exact rejected h.enough pre.frame.trace (noCapacity (by omega)) _

end Program.LaneCashOriginal
