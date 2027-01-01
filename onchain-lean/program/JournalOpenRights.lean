import JournalOpenFacts

namespace Program.JournalOpenRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr keyPtr)
open Governance (asBytes field)
open BankWire (message)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}

variable {count : Ptr}
open JournalOpenStored (Written)
open JournalOpenBank (Bank)
open JournalOpenRent (settle)
open CreateBank (funds)
open JournalOpenFacts (empty)

theorem receipt (b : Bank s p len xs env rt rows)
    (ok : settle s (accPtr p xs 0) (JournalOpen.entry p s) = some t) :
    ∃ f n, rows = Fixed.list f [] ∧
      commit rt (message s p xs len) rows = some (result rt (message s p xs len) f n) ∧
      proposed rt (message s p xs len) f = some n ∧ permitted rt (message s p xs len) f ∧
      Written s t (slots p len xs) rt (message s p xs len) f n ∧
      JournalOpenFacts.Empty t (slots p len xs) (message s p xs len) f ∧
      JournalOpenBank.Tried s p len xs rows := by
  cases op : JournalOpen.entry p s with
  | err c st => rw [op] at ok;contradiction
  | ok x u =>
    cases x
    obtain ⟨f,n,rfl,req,permit,write,eq⟩ := JournalOpenRent.settled b op
    rw [op,settle] at ok
    split at ok
    · rename_i yes
      cases ok
      have ask : asked rt (message s p xs len) f = some n := by
        rw [proposed] at req
        split at req
        · exact req
        · contradiction
      have called : JournalOpenRule.called rt (message s p xs len) (f.list []) = true :=
        Option.isSome_iff_exists.mpr ⟨n,ask⟩
      exact ⟨f,n,rfl,by rw [eq,ite_eq_left yes],req,permit,write,empty write permit.2.2,
        (JournalOpenBank.reached b).mpr called⟩
    · contradiction

/-- External market-reserve relation. These identities come from the
independently validated SPL account and the reserve setup. The journal
instruction itself receives no vault, mint or token balance. -/
structure Reserve (rt : Runtime) (f : Fixed) (vault mint authority : Key) : Prop where
  recorded : key f.insurance.raw 42 = vault
  denomination : key f.dom.raw 12 = mint
  address : rt.env.derive [Creation.seed "ins_vault",field f.market.raw 42 4,asBytes mint,
    [byte f.insurance.raw 74]] = some vault
  authorityKey : rt.env.derive [Creation.seed "ins_auth",field f.market.raw 42 4,
    [byte f.insurance.raw 75]] = some authority

/-- Post-state links from the journal through the unchanged insurance
record to that reserve. This states no bound on spendable vault cash. -/
structure Bound (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed)
    (vault mint authority : Key) : Prop where
  insurance : readPubkey s (dataPtr q.y+74) = readPubkey s (keyPtr q.i)
  market : readPubkey s (dataPtr q.y+42) = readPubkey s (dataPtr q.i+10)
  reserve : AccountImage.KeyAt s (dataPtr q.i+42) vault
  denomination : AccountImage.KeyAt s (dataPtr q.d+12) mint
  address : rt.env.derive [Creation.seed "ins_vault",field f.market.raw 42 4,asBytes mint,
    [s.readU8 (dataPtr q.i+74)]] = some vault
  authorityKey : rt.env.derive [Creation.seed "ins_auth",field f.market.raw 42 4,
    [s.readU8 (dataPtr q.i+75)]] = some authority

theorem vault {vault mint authority : Key} (reserve : Reserve rt f vault mint authority)
    (req : proposed rt msg f = some bump) (permit : permitted rt msg f)
    (write : Written s t q rt msg f bump) : Bound t q rt f vault mint authority := by
  have vacant := empty write permit.2.2
  have head := (JournalOpenPlan.proposedIff.mp req).2.2.1
  have wide := head.2.2.2.2.2.1.2.1
  have dom := head.2.2.2.1.2.1
  have linked : key f.insurance.raw 10 = f.market.raw.account.key := permit.2.1.2.2.2.2.1
  have tag : t.readU8 (dataPtr q.i+74) = byte f.insurance.raw 74 :=
    AccountImage.asByte write.insurance 74 (by omega)
  have auth : t.readU8 (dataPtr q.i+75) = byte f.insurance.raw 75 :=
    AccountImage.asByte write.insurance 75 (by omega)
  have market : AccountImage.KeyAt t (dataPtr q.i+10) (key f.insurance.raw 10) :=
    AccountImage.asKey write.insurance 10 (by omega)
  refine ⟨(AccountImage.keyEq vacant.source write.source).mpr rfl,
    (AccountImage.keyEq vacant.market market).mpr linked.symm,?_,?_,?_,?_⟩
  · rw [←reserve.recorded]
    exact AccountImage.asKey write.insurance 42 (by omega)
  · rw [←reserve.denomination]
    exact AccountImage.asKey write.domain 12 (by omega)
  · rw [tag];exact reserve.address
  · rw [auth];exact reserve.authorityKey

/-- Neither balance in the encoded result wraps. The payer supplies
the deficit only, leaving an above-rent balance intact. -/
theorem balances (write : Written s t q rt msg f bump) :
    (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat = funds t q.g ∧
    (UInt64.ofNat (charge rt f+f.journal.funds.toNat)).toNat = funds t q.y ∧
    funds t q.y = max (cost rt) f.journal.funds.toNat := by
  have small (a : Ptr) : funds t a < 2^64 := UInt64.toNat_lt _
  rw [←write.debit,←write.credit,UInt64.toNat_ofNat',UInt64.toNat_ofNat',
    Nat.mod_eq_of_lt (small _),Nat.mod_eq_of_lt (small _),write.credit]
  exact ⟨rfl,rfl,by unfold charge;omega⟩

/-- Reapplying this initializer to the same post-images cannot reset
a budget. This includes a changed limit and replenished payer. -/
theorem once (f : Fixed) (prior next : Bytes) (n : UInt8) (g : Row) (rt : Runtime) :
    attempt rt next (g :: (result rt prior f n).tail) = none := by
  simp [result,attempt,proposed,vacant,created]

end Program.JournalOpenRights
