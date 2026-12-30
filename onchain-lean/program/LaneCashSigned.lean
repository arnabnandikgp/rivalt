import LaneCashDependencies

namespace Program.LaneCashSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (bound)
open LaneCashHost (clearing)
open BankTable (descriptor)
open BankWire (message)
open LaneCashSerial (fixedRows Input)
open CollectTable (input)
open LaneCashRoute (openCall)
open LaneCashCurrent (Front)
open LaneCashOpen (beginRun)
open LaneCashAllocate (base)
open LaneCashProjected (predicted RequestOK Output Refusal Result)
open LaneCashExternal (External)
variable {s t z post : SvmState} {rt : LaneCashHost.Runtime} {p len : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i : Nat} {accounts : List Raw}
    {h : Input s p len xs keys}

structure Context (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) (keys : Nat → Key) (accounts : List Raw) : Prop where
  input : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  first : BankCashAliases.First xs keys
  rows : LaneEndProjected.Matches s p xs keys accounts
  bank : ¬ BankAlias.Distinct keys xs.length → LaneCashProjectedKeys.Consistent rt.venue accounts
  space : 4240 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = rt.venue.clock.slot
  time : s.unixTimestamp.toBitVec.toInt = rt.venue.clock.time
  passive : ∀ i, 9 ≤ i → i < xs.length → (descriptor xs i).isExecutable = 0
  addresses : 9 ≤ xs.length → xs.length ≤ 255 → LaneCashAuthorize.Services s p len xs rt
  calls : BankAlias.Distinct keys xs.length → 9 ≤ xs.length → xs.length ≤ 73 →
    bound (clearing rt) (fixedRows s p xs) (message s p xs len) = true →
    ∀ t z, openCall p len xs s = .ok () t → beginRun p len xs t = .ok (base t) z →
      External s z p len (base t) xs rt

variable (c : Context s p len xs rt keys accounts)
include c

theorem profile : LaneCashEntry.Profile s p len xs rt keys := by
  refine ⟨c.input,c.canonical,c.space,c.aligned,c.slot,c.time,c.passive,c.addresses,?_⟩
  intro h t op cap fresh z started init
  have space := c.space
  have lo := h.enough
  have svc := c.addresses lo (by omega)
  have view := LaneCashAuthorize.view h svc (by omega)
  have front : Front (clearing rt) (fixedRows s p xs) (message s p xs len) := by
    rcases LaneCashAuthorize.decision view svc with ⟨_,_,_,yes⟩|⟨_,_,err,_⟩
    · exact yes
    · rw [op] at err;contradiction
  have ok := (LaneCashCurrent.agreement front).trans fresh
  have level := init.frame.level
  exact LaneCashDependencies.chain init svc.program ok (by omega)
    (c.calls ((BankAlias.distinct c.canonical).mp h.witness.original) lo cap ok t z op started)

theorem complete :
    Result s p len xs rt keys accounts (predicted s p len xs rt accounts) (LaneCash.entry p s) :=
  LaneCashProjected.complete (profile c) c.first c.rows c.bank

theorem decision : (predicted s p len xs rt accounts).committed = true ↔
    ∃ post, LaneCash.entry p s = .ok () post :=
  LaneCashProjected.decision (profile c) c.first c.rows c.bank

theorem accepted : RequestOK s p len xs rt keys ↔
    ∃ post, LaneCash.entry p s = .ok () post ∧
      Output s post p len xs rt keys (predicted s p len xs rt accounts) :=
  LaneCashProjected.accepted (profile c) c.first c.rows c.bank

theorem refused : ¬ RequestOK s p len xs rt keys ↔
    ∃ code post, LaneCash.entry p s = .err code post ∧
      Refusal s post p len xs rt keys accounts (predicted s p len xs rt accounts) code :=
  LaneCashProjected.refused (profile c) c.first c.rows c.bank

end Program.LaneCashSigned
