import LaneCashExternal

namespace Program.LaneCashDependencies
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts bound terms)
open LaneCashHost (clearing)
open Governance (field)
open BankWire (message)
open LaneCashSerial (fixedRows Input table Started)
open LaneCashSerialInput (data)
open LaneCashGeometry (sizes)
open BankWithdrawalLayout (zone)
open BankWithdrawalTable (tailRows)
open LaneCashPlan (Plan)
open LaneCashSample (amountWord)
open LaneCashPlacementBounds (pages tail above)
open LaneCashPreReads (control reads pointers)
open LaneCashPreSite (later program site)
open LaneCashExternal (External)
variable {s t u z w : SvmState} {rt : LaneCashHost.Runtime} {p len ctx : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {used : Nat} {msg : Bytes} {ac : Accounts}
    {e : FirmRule.Env} {supply : RiskWire.Keys} {older : List Key} {h : Input s p len xs keys}
    {plan : Plan}

theorem linked (ok : bound e ac msg = true) :
    field ac.execution 75 4 = field ac.layout 42 4 := by
  have dir := (LaneCashAccess.admission.mp ok).2.2.2.2.2.2.2.2.2.2.2.2.1
  simp only [LaneCashWire.directory,Bool.and_eq_true,beq_iff_eq] at dir
  grind only

variable (init : Started s z p len ctx xs keys rt.venue used h)
    (prog : Address.Stored s (OwnerPair.program p xs len) (clearing rt).clearing)
    (ok : bound (clearing rt) (fixedRows s p xs) (message s p xs len) = true)
    (room : 2944 < z.stackSp.toNat) (ext : External s z p len ctx xs rt)
include init prog ok room ext

theorem chain :
    LaneCashChain.Services (zone (table h) keys) z ctx (data p xs 3) (data p xs 5) (data p xs 4)
      (data p xs 6) (data p xs 8) (amountWord (message s p xs len)) (data p xs 7)
      (fixedRows s p xs) (tailRows s p xs) rt.venue (terms (message s p xs len)) := by
  have sz := sizes ok
  have lo := h.enough
  constructor
  · intro live
    have src := ext.source live
    exact ⟨program init prog,above (table h) (by omega),linked ok,src.envelope,by omega,src.call⟩
  · intro older t op pre
    constructor
    · intro dir
      have w := ext.withdrawal t op dir
      obtain ⟨supply,derived,lookups,canonical⟩ := w.lookup
      exact ⟨⟨supply,site init pre prog sz room derived lookups,canonical⟩,
        reads init pre sz,pointers init pre sz,w.posting⟩
    · intro live plan u planned step
      have dst := ext.destination t op live plan u planned step
      have endAt := tail (table h) h.canonical lo sz
      rw [← (control init pre).1] at endAt
      exact ⟨later init pre prog,endAt,(ext.source live).envelope,dst.assigned,pages (table h) keys,dst.call⟩

end Program.LaneCashDependencies
