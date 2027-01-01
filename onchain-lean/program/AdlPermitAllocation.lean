import AdlPermitHeader
import MarketReservesFind

namespace Program.AdlPermitAllocation
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open OwnerScratch (Below pair writePair writeWord)
open BankSetupSearch (base Scratch)
open AdlPermitWire (allocate)
open MarketReservesFind (Service Permit)
open MarketReservesPay (Valid Allocated)
open CreateBank (funds)
open AdlPermitHeader (Images)
variable {k : UInt8}

def args (s : SvmState) (q : Slots) :=
  let buf := base s
  let a := {s with stackSp := buf}
  let b := a.writeU64 (buf+145) 0x687475615f6c6461
  let c := pair b buf 0 (buf+145) 8
  let d := pair c buf 16 (keyPtr q.e) 32
  let v := pair d buf 32 (keyPtr q.role) 32
  pair v buf 48 (q.ix+8) 8

theorem scratch (room : 160 ≤ s.stackSp.toNat) (q : Slots) : Scratch s (args s q) := by
  have top := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have word := writeWord start 145 0x687475615f6c6461 (by change (base s).toNat+145+8 ≤ _;omega)
  have first := writePair word 0 (base s+145) 8 (by change (base s).toNat+0+16 ≤ _;omega)
  have e := writePair first 16 (keyPtr q.e) 32 (by change (base s).toNat+16+16 ≤ _;omega)
  have role := writePair e 32 (keyPtr q.role) 32 (by change (base s).toNat+32+16 ≤ _;omega)
  exact ⟨room,writePair role 48 (q.ix+8) 8 (by change (base s).toNat+48+16 ≤ _;omega),rfl⟩

theorem issue (s : SvmState) (q : Slots) :
    allocate q s = MarketReserves.allocate q.g q.dst q.sys q.pid q.pid 208 (base s) 4 (args s q) := rfl

abbrev System (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle) :=
  Service s (args s q) q.g q.dst q.sys q.pid q.pid 208 4 rt b.g b.dst b.sys rt.env.program (seeds b msg)

abbrev Staged (s t : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) :=
  Allocated s t q.g q.dst q.pid 208 rt b.g b.dst rt.env.program

theorem permit (im : Images s q rt b) :
    Permit s q.g 208 rt b.dst (seeds b msg) k ↔ proposed rt msg b k := by
  have bal : funds s q.g = b.g.funds.toNat := congrArg UInt64.toNat im.g.balance
  rw [Permit,bal]
  rfl

theorem valid (h : header rt b) : Valid b.g b.sys :=
  ⟨h.1.1,h.1.2.1,h.2.2.1,h.2.2.2⟩

theorem applied (im : Images s q rt b) (h : header rt b) (svc : System s q rt msg b)
    (op : allocate q s = .ok k t) : proposed rt msg b k ∧ Staged s t q rt b := by
  rw [issue] at op
  obtain ⟨req,post⟩ := MarketReservesFind.applied svc (valid h) op
  exact ⟨(permit im).mp req,post⟩

theorem possible (im : Images s q rt b) (h : header rt b) (svc : System s q rt msg b)
    (req : proposed rt msg b k) : ∃ t, allocate q s = .ok k t := by
  simp only [issue]
  exact MarketReservesFind.possible svc (valid h) ((permit im).mpr req)

theorem funded (im : Images s q rt b) (h : header rt b) (svc : System s q rt msg b)
    (op : allocate q s = .ok k t) :
    let due := MarketReservesRule.price rt b.dst 208
    funds t q.g = b.g.funds.toNat - due ∧ funds t q.dst = due + b.dst.funds.toNat ∧
    funds t q.g + funds t q.dst = b.g.funds.toNat + b.dst.funds.toNat := by
  obtain ⟨req,staged⟩ := applied im h svc op
  have bal : funds s q.g = b.g.funds.toNat := congrArg UInt64.toNat im.g.balance
  have yes := (permit im).mpr req
  obtain ⟨debit,credit,_⟩ := PrefundBank.balances staged.1 yes.2.2
  rw [bal] at debit
  have cap := req.2.2
  refine ⟨debit,credit,?_⟩
  change funds t q.g = b.g.funds.toNat - MarketReservesRule.price rt b.dst 208 at debit
  change funds t q.dst = MarketReservesRule.price rt b.dst 208 + b.dst.funds.toNat at credit
  omega

end Program.AdlPermitAllocation
