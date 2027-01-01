import PlacementRequestCheck

namespace Program.PlacementRequestRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementChosen (cursor Chosen)
open PlacementBranchStart (buffer)
open PlacementContextData (Inputs)
open MakerClock (ptr stamp)
variable {s t u v z : SvmState} {p len height mask i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {rt : StartRule.Runtime} {keys : Nat → Key} {k : Key} {b : UInt8}
    {ip : Raw} {used : Nat}

open PlacementPositionRoute (request)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs)
open PlacementContext (base state)
open CollectSequence (bind)
variable {ctx slot now prior : Ptr}

def prepare (p len : Ptr) (xs : List SerializedAccSpec) (i ctx : Ptr) :=
  let x := slots p xs len
  PlacementDeparture.prepare ctx (dataPtr x.exec) (dataPtr (cursor p xs i)) (dataPtr x.layout)

def check (t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (i ctx slot now : Ptr) (b : UInt8) :=
  let x := slots p xs len
  let ix := OwnerPair.message p xs
  let pos := cursor p xs i
  PageOrderRequest.checkWith ix len (dataPtr x.order) (keyPtr x.ma) (keyPtr pos)
    (dataPtr pos) (keyPtr x.order) (buffer (stamp t)) (dataPtr x.sig) (dataPtr x.market)
    (keyPtr x.actor) (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.risk) slot now b
    (PlacementCallback.read (dataPtr x.status) (dataPtr x.risk) slot now (keyPtr x.ma)
      (keyPtr pos) (dataPtr pos) (dataPtr x.exec) (dataPtr x.market) (prepare p len xs i ctx))

def post (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (mask i ctx prior : Ptr) :=
  let x := slots p xs len
  PlacementFlat.post true true ctx (dataPtr x.ma) (dataPtr x.exec) (dataPtr (cursor p xs i))
    (dataPtr x.order) (OwnerPair.message p xs) (endArgs s p xs len) (keyPtr x.actor) (keyPtr x.ma)
    (dataPtr x.risk) prior true (PlacementExtras.complete (count xs) (mask ||| (1 <<< i)))

theorem parts (s t u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (mask i ctx : Ptr) (b : UInt8) :
    request s (stamp t) p len (ptr t) xs mask i ctx b u =
      (check t p len xs i ctx (u.readU64 (ptr t)) (u.readU64 (ptr t+32)) b >>=
        post s p len xs mask i ctx) u := by
  have first : loadU64 (ptr t) 0 u = .ok (u.readU64 (ptr t)) u := by
    simp only [loadU64,UInt64.add_zero];rfl
  have next : loadU64 (ptr t) 32 u = .ok (u.readU64 (ptr t+32)) u := rfl
  unfold request
  rw [bind first,bind next]
  rfl

def Terms (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (ip : Raw)
    (rt : StartRule.Runtime) (slot now prior : Ptr) :=
  let y := rows s p xs
  PackedApproval.Request rt (BankWire.message s p xs len) y.sig y.market y.ma y.exec y.risk y.status
    y.order ip y.actor.account.key slot now prior

def Retains (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i ctx : Ptr) :=
  ∀ v, prepare p len xs i ctx u = .ok () v → ∃ n, Frame s v n

variable (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys) (chosen : Chosen s p xs e i ip)
    (facts : Inputs s t z u p len xs e mask i k b) (service : rt.find = e.derive)
    (derived : e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
      some (k,b)) (retain : Retains s u p len xs i (base z))
include h ready tail chosen facts service derived retain

theorem atClock :
    check t p len xs i (base z) slot now b u = .ok prior v ↔
      Terms s p len xs ip rt slot now prior ∧ prepare p len xs i (base z) u = .ok () v := by
  have images := PlacementRequestImage.entry h ready tail chosen facts service derived
  unfold check Terms
  apply PlacementRequestCheck.check images
  intro w ok
  obtain ⟨n,fr⟩ := retain w ok
  obtain ⟨im,route,page,pos⟩ := PlacementRequestImage.reads h ready tail chosen fr
  exact ⟨im,route,page.bytes,pos.bytes⟩

theorem accepted :
    request s (stamp t) p len (ptr t) xs mask i (base z) b u = .ok () v ↔
      ∃ prior w, Terms s p len xs ip rt (u.readU64 (ptr t)) (u.readU64 (ptr t+32)) prior ∧
        prepare p len xs i (base z) u = .ok () w ∧ post s p len xs mask i (base z) prior w = .ok () v := by
  rw [parts,bind_ok_iff]
  simp only [atClock h ready tail chosen facts service derived retain,and_assoc]

end Program.PlacementRequestRoute
