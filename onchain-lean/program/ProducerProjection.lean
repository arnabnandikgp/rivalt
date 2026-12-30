import ProducerDecision

namespace Program.ProducerProjection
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
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)
open ProducerApproval (gateApproval verify Approved)
variable (h : Services s p len xs env addr) (many : 9 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openMargin p len xs s = .ok mb t) (b : openReg p len xs t = .ok rb u)
open ProducerLayout (marginImage registrationImage)
variable (ok : late p len xs u = .ok () v) (saved : finish p xs mb rb v = .ok () post)
open CreateBank (cost Allocated)
open ProducerRegistration (allocated firstCall bothCalls attempts funded)
open ProducerLate (Checks)
open ProducerLedger (slots balances result ledger Written)
open ProducerDecision (Plan Allows requests fees)

def prediction (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  if xs.length = 9 then
    ProducerRegistration.run (runtime s env addr) (message s p xs len) (slots s p xs) (balances s p xs)
  else none

abbrev remainder (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  let amount := funds s (payer p xs)
  let total := cost s 1698 + cost s 215
  amount = total ∨ total + 128*s.rent.lamportsPerByteYear.toNat ≤ amount

theorem fundsOK (fits : cost s 1698 + cost s 215 ≤ funds s (payer p xs)) :
    funded (runtime s env addr) (funds s (payer p xs)) = true ↔ remainder s p xs := by
  rw [funded,decide_eq_true_eq,fees]
  exact and_iff_right fits

theorem valid (req : requests s p xs len env addr = some (mb,rb)) :
    Select s p len xs ∧ funds s (margin p xs) = 0 ∧ funds s (reg p xs) = 0 := by
  unfold requests bothCalls at req
  simp only [Bind.bind,Option.bind_eq_some_iff] at req
  obtain ⟨k,one,rest⟩ := req
  unfold firstCall slots balances at one
  cases m : funds s (margin p xs) with
  | succ => rw [m] at one;contradiction
  | zero =>
    rw [m] at one
    unfold balances at rest
    cases r : funds s (reg p xs) with
    | succ => rw [r] at rest;contradiction
    | zero =>
      simp [guard,Option.bind_eq_some_iff] at one
      refine ⟨⟨?_,?_⟩,rfl,rfl⟩
      · rw [message,BankWire.length] at one
        exact one.1.2.1
      · exact one.1.1

theorem denied (no : ¬Allows s p xs len env addr) : prediction s p xs len env addr = none := by
  unfold prediction
  split
  · rename_i nine
    unfold balances slots
    cases m : funds s (margin p xs) with
    | succ => rfl
    | zero =>
      cases r : funds s (reg p xs) with
      | succ => rfl
      | zero =>
        cases req : requests s p xs len env addr with
        | none =>
          unfold requests slots balances at req
          rw [m,r] at req
          simp [ProducerRegistration.run,req]
        | some pair =>
          obtain ⟨mb,rb⟩ := pair
          have bad : ¬(cost s 1698 + cost s 215 ≤ funds s (payer p xs) ∧
              Checks s p xs len (runtime s env addr)) := fun hit => no ⟨mb,rb,req,hit⟩
          unfold requests slots balances at req
          rw [m,r] at req
          simp [ProducerRegistration.run,req,guard]
          unfold Checks ProducerLate.Roles Approved at bad
          unfold message at bad
          simp [funded,fees,message,BankWire.length]
          grind
  · rfl

theorem cash (write : Written s post p xs len (runtime s env addr) mb rb) :
    funds post (payer p xs) = funds s (payer p xs) - (cost s 1698+cost s 215) := by
  have eq := write.money
  simp only [balances,ledger,List.cons.injEq] at eq
  exact eq.2.1

theorem project (plan : Plan s p xs len env addr mb rb)
    (write : Written s post p xs len (runtime s env addr) mb rb) :
    prediction s p xs len env addr =
      if remainder s p xs then some (result s post p xs) else none := by
  obtain ⟨req,fits,⟨roles,wide,nine,approve⟩⟩ := plan
  obtain ⟨_,m,r⟩ := valid req
  have width : 44 ≤ (message s p xs len).length := by rw [message,BankWire.length];exact wide
  rw [prediction,ite_eq_left nine,result,write.cap,write.registration,write.money]
  unfold requests balances slots at req
  rw [m,r] at req
  unfold slots balances
  rw [m,r]
  have reduce {α : Type} (f : UInt8 × UInt8 → Option α) : (some (mb,rb) >>= f) = f (mb,rb) := rfl
  unfold Approved at approve
  simp only [ProducerRegistration.run,req,reduce,roles.1,roles.2,approve,Option.isNone_none,
    width,decide_true,Bool.true_and,Bool.and_true]
  split
  · next yes =>
      have good := (fundsOK (env := env) (addr := addr) fits).mpr yes
      rw [good]
      rw [ProducerRegistration.cost,ledger,ProducerRent.price s env addr 1698,ProducerRent.price s env addr 215]
      rfl
  · next no =>
      have bad := Bool.eq_false_iff.mpr (mt (fundsOK (env := env) (addr := addr) fits).mp no)
      rw [bad]
      rfl

end Program.ProducerProjection
