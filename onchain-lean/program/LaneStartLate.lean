import LaneStartApproval

namespace Program.LaneStartLate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartFront (Prepared Full)
open LaneStartServices (Services rent)
open LaneStartScope (Scope retained later together)
open LaneStartWire (identities)
variable (h : Services s p len xs env addr) (many : 14 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openPos p len xs s = .ok mb t) (b : openLane p len xs t = .ok rb u)

open LaneStartAfter (scope Search)
open LaneStartApproval (shape verify Approved)
variable (lookup : Search s u p len xs addr)

def Roles (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (rt : FirmWriteRule.Runtime) :=
  let r := row s p xs
  identities rt.env (r 0) (r 1) (r 2) (r 3) (r 4) (r 5) (r 6) (r 9) (r 10) = true

def Checks (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (rt : FirmWriteRule.Runtime) :=
  Roles s p xs rt ∧ 24 ≤ len.toNat ∧ xs.length = 14 ∧ Approved s p xs

def auth (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  FirmEnroll.protocol (gov p xs) (cfg p xs) (program p xs len)
  LaneStartAccess.linked (reg p xs) (producer p xs) (code p xs)
  LaneStartAccess.identities (payer p xs) (reg p xs) (margin p xs)
    (market p xs) (budget p xs) (program p xs len)

theorem parts : late p len xs = (auth p len xs >>= fun _ =>
    (shape len xs >>= fun _ => verify p xs)) := by
  simp only [late,auth,shape,verify,GovernRole.assoc]

include h many front a b lookup

theorem roles : Spec u (auth p len xs u) 464 (Roles s p xs (runtime s env addr)) := by
  have tab := h.initial.tab
  have fr := scope h a b
  have room := (h.second _ _ _ _ a b).2.1
  have g := (retained tab many (i:=0) (by omega) (by decide) (by decide) (by decide) fr).1
  have c := (retained tab many (i:=2) (by omega) (by decide) (by decide) (by decide) fr).1
  have first := FirmEnrollProtocol.spec (gov:=row s p xs 0) (e:=(runtime s env addr).env)
    g.info.address c.toImage front.2.2.2.2.1 (by omega) (h.protocol _ _ _ _ a b)
  have full := LaneStartAfter.full h many front a
  unfold Roles auth
  rw [LaneStartBindings.equivalent full.2]
  refine combine (b:=392) first ?_
  intro v _ next
  have after := later fr next
  have im := LaneStartAfter.input h many front a b lookup next
  have prod := (retained tab many (i:=9) (by omega) (by decide) (by decide) (by decide) after).1
  have programData := (retained tab many (i:=10) (by omega) (by decide) (by decide) (by decide) after).1
  exact before (LaneStartBindings.linked im.registration im.rs prod.info programData.info)
    (LaneStartAuthority.spec im)

theorem spec : Spec u (late p len xs u) 512 (Checks s p xs len (runtime s env addr)) := by
  rw [parts]
  apply GovernCheck.change (combine (roles h many front a b lookup) fun v _ fr =>
    LaneStartApproval.checked h many front a b fr)
  simp only [Checks,and_assoc]

end Program.LaneStartLate
