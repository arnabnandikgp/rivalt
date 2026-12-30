import BankRegMiddle

namespace Program.BankRegSearch
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow BankRegMiddle
variable {op : Op} {g d pid sys buf count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open OwnerScratch CreateSingle

/- Execution registration uses 152 bytes. The residual needs 168.
Both reserve the search result at 112 and bump at 144. -/
structure Area (s t : SvmState) (buf : Ptr) : Prop where
  keep : Below s t buf
  limit : buf.toNat+152 ≤ s.stackSp.toNat
  rent : t.rent = s.rent

theorem execution (room : 152 ≤ s.stackSp.toNat) (financial : Ptr) :
    Area s (RegisterExec.args s financial) (RegisterExec.buf s) := by
  let b := RegisterExec.buf s
  have top : b.toNat+152 ≤ s.stackSp.toNat := by
    unfold b RegisterExec.buf
    rw [u64_sub_toNat_noWrap (by exact room),show (152:Ptr).toNat = 152 by rfl]
    omega
  have start : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have word := RegisterLookup.writeFour start 145 0x63657865 (by change b.toNat+145+4 ≤ _;omega)
  have first := writePair word 0 (b+145) 4 (by change b.toNat+0+16 ≤ _;omega)
  exact ⟨writePair first 16 (AccountView.keyPtr financial) 32
    (by change b.toNat+16+16 ≤ _;omega),top,rfl⟩

theorem preserved (h : Area s t buf) (ok : search t buf count pid = .ok 0 u) :
    Below s u buf ∧ u.rent = s.rent := by
  have endAt := h.limit
  have hi := s.stackSp.toNat_lt
  have out : (buf+112).toNat = buf.toNat + 112 :=
    u64_add_ofNat_toNat_noWrap (k := 112) (by omega)
  have bump : (buf+144).toNat = buf.toNat + 144 :=
    u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  refine ⟨⟨(tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok).trans h.keep.sp,?_⟩,
    (BankSetupSearch.schedule ok).trans h.rent⟩
  intro j low
  exact (CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (h.keep.keep j low)

structure Service (s t : SvmState) (g d sys pid buf count space : Ptr) (e : Env)
    (o a y : Raw) (seeds : List Bytes) : Prop where
  derives : e.derive seeds = CreateFind.result buf (search t buf count pid)
  bank : CreateFresh.Ready o a y 0 → ∀ b, e.derive seeds = some (a.account.key,b) →
    ∀ u, search t buf count pid = .ok 0 u →
    Bank (CreateFind.finish u buf count) g d sys pid space buf o.account.key e.runtime.clearing (funds s g)

theorem mapping (wire : BankObserved.Input s p xs len)
    (input : CreateFresh.Linked s g d sys o a y 0)
    (h : Service s t g d sys pid buf count space e o a y seeds)
    (f : Frame s u used) (schedule : u.rent = s.rent)
    (sc : Area u t buf) (small : count ≤ 5) :
    Mapping s t g d sys pid buf count space e o a y seeds := by
  have low := wire.low
  have high : ACC_MEM_LO.toNat + 8 ≤ 2^64 := by decide
  have edge := sc.limit
  have level := f.level
  refine ⟨input,by omega,small,h.derives,?_,?_,h.bank⟩
  · intro z yes
    have addr := keyAfter input.dest.address f
    exact (keepInput addr.bytes addr.above (preserved sc yes).1).data
  · intro z yes
    exact (preserved sc yes).2.trans schedule

end Program.BankRegSearch
