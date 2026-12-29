import BankObservationRoute

namespace Program.BankObservationRuntime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}
open BankObservationInputs BankObservationFeed BankOriginal
open BankObservationRequired BankObservationDecision
open BankObservationBank BankObservationRoute

structure Services (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) (lookup : Derive) : Prop where
  reader : BankObservationReader.Reader s p xs len e
  plain : xs.length = 5 → ∀ t, auth (slots p xs 4 len) 1 (start s) = .ok () t →
    Source s t p xs lookup 4
  funding : xs.length = 6 → ∀ t, auth (slots p xs 5 len) 2 (start s) = .ok () t → Fund s t p xs len e
  funded : xs.length = 6 → ∀ t u, auth (slots p xs 5 len) 2 (start s) = .ok () t →
    fund (slots p xs 5 len) t = .ok () u → Source s u p xs lookup 5

structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (lookup : Derive) : Prop where
  serialized : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  id : BankWire.program s p xs len = e.runtime.clearing
  passive : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    (descriptor xs i).owner = receiver s p xs len → (descriptor xs i).isExecutable = 0
  room : 784 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time
  service : 8 ≤ len → Selected xs (message s p xs len) → Body xs (receiver s p xs len) →
    Services s p xs len e lookup

theorem links (h : Runtime s p xs len e keys lookup) (sel : Selected xs (message s p xs len))
    (b : Body xs (receiver s p xs len)) : Plain s p xs len e lookup ∨ Funded s p xs len e lookup := by
  have n : xs.length = 5 ∨ xs.length = 6 := sel.imp And.left And.left
  have orig := BankObservationRequired.distinct n b
  have wide := BankObservationRequired.width sel
  have calls := h.service wide sel b
  have data (i n : Nat) (idx : i < xs.length) (f : Field xs i n (receiver s p xs len)) :
      Data xs i n := ⟨idx,f.width,h.passive i idx f.original f.owner⟩
  have common : BankObservation.Common s p xs len e :=
    ⟨⟨h.serialized.wire,h.serialized.low,orig⟩,h.id,data 0 82 (by omega) b.records.domain,
      data 1 83 (by omega) b.records.market,data 2 51 (by omega) b.records.state,
      data 3 243 (by omega) b.records.risk,h.room,h.aligned,h.slot,h.now⟩
  have width := b.feed.width
  rcases sel with ⟨five,tag⟩|⟨six,tag⟩
  · rw [five] at width
    exact .inl ⟨common,five,wide,tag,width,calls.reader,calls.plain five⟩
  · rw [six] at width
    exact .inr ⟨common,six,wide,tag,width,data 4 283 (by omega) (b.funding six),
      calls.reader,calls.funding six,calls.funded six⟩

end Program.BankObservationRuntime
