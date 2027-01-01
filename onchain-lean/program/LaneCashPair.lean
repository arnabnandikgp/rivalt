import LaneCashLocate
import CollectPoolLocator

namespace Program.LaneCashPair
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}
open CollectShardCheck (Valid Links)
open CollectShard (Derived)
variable {slot : Ptr} {market : UInt32}
open LaneCashWire (Accounts)
open LaneCashPlan (load)
open LaneCashSchema (valid)
variable {a : Accounts} {l pool : Raw} {lk pk : Key}
open LaneCashLocate (Services Loaded)
open CollectPoolLocator (Located Sized)
variable {la pa : Ptr} {D : CollectPoolLocator.Layout}

theorem ledger (v : View s ctx xs used) (atPtr : Located D.ptr (s.readU64 (ctx+152)) xs)
    (room : 96 ≤ s.stackSp.toNat) (addr : LaneCashDerive.address s ctx = some lk)
    (sel : RiskWire.lookup xs lk = some l) (op : LaneCashPool.ledger ctx s = .ok la t) :
    la = D.ptr lk := by
  obtain ⟨w,fr,key,eq⟩ := LaneCashDerive.found v room addr
  have tab := advance v fr
  have held := CollectPoolLocator.readCursor v fr
  obtain ⟨left,hit,le,post⟩ := CollectSearch.search xs key (entries tab.tab) tab.size
  rw [sel] at post
  obtain ⟨nz,item,acc,entry,skip⟩ := post
  have ptr := CollectPoolLocator.index tab.tab (addr:=D.ptr) (by rw [held];exact atPtr)
    item (skip w (fun _ _ => rfl))
  have change := marked tab (w.readU64 (ctx+24)-left)
  have stable := change.above tab.lo tab.hi
  have z : left ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at nz;omega
  have lookup : LaneCashLookup.select ctx (LaneEndCashFind.buf s+56) w =
      .ok acc (CollectLookup.mark w ctx (w.readU64 (ctx+24)-left)) := by
    rw [LaneCashLookup.selected hit rfl rfl le,ite_eq_right z]
    exact (CollectLookup.bindStep (skip _ stable) (fun a => inputAddr a 164)).trans
      (inputAddr_ok (room:=164) entry.low (by have := entry.high;change acc.toNat+164 < 2^64;omega) _)
  rw [eq,CollectSequence.bind lookup] at op
  rw [← (RiskWire.lookup_bound sel).2,ptr]
  simp only [LaneCashLookup.inspect,bind_ok_iff,pure_ok_iff] at op
  grind

theorem addresses (h : Services s ctx slot xs used e a lk pk market)
    (atPtr : Located D.ptr (s.readU64 (ctx+152)) xs)
    (ok : load e a xs = some (l,pool)) (out : Loaded s u ctx slot xs used l pool la pa) :
    dataPtr la = D.ptr l.account.key ∧ dataPtr pa = D.ptr pool.account.key := by
  obtain ⟨t,next,fr,first,second⟩ := out.steps
  obtain ⟨sel,_,found,_⟩ := (LaneCashKeys.rule h.keys).mp ok
  have lo := h.view.lo
  have hi := h.view.hi
  have pos : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  have cursor : t.readU64 (ctx+152) = s.readU64 (ctx+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega) (.inr (by omega)))
  have room := h.room
  have depth := fr.level
  rw [(RiskWire.lookup_bound sel).2,(RiskWire.lookup_bound found).2]
  exact ⟨ledger h.view atPtr (by omega) h.ledger sel first,
    CollectPoolLocator.resolve next (by rw [cursor];exact atPtr) (by omega) (h.shard t fr) found second⟩

theorem sizes (ok : load e a xs = some (l,pool)) (keys : LaneCashKeys.Keys e a lk pk market) :
    l.data.length = 76 ∧ pool.data.length = 88 ∧ l ∈ xs ∧ pool ∈ xs := by
  obtain ⟨sel,vl,found,vp⟩ := (LaneCashKeys.rule keys).mp ok
  exact ⟨((LaneCashSchema.header e l).mpr vl.2.1).2.2.1,
    ((CollectShardCheck.header e pool).mpr vp.2.1).2.2.1,
    (RiskWire.lookup_bound sel).1,(RiskWire.lookup_bound found).1⟩

theorem layout (h : Services s ctx slot xs used e a lk pk market)
    (atPtr : Located D.ptr (s.readU64 (ctx+152)) xs) (sz : Sized D xs)
    (low : ctx.toNat+472 ≤ 0x400000000)
    (ok : load e a xs = some (l,pool)) (out : Loaded s u ctx slot xs used l pool la pa) :
    LaneCashJournal.Layout ctx (dataPtr la) (dataPtr pa) := by
  obtain ⟨lenL,lenP,memL,memP⟩ := sizes ok h.keys
  have left := (sz l memL).trans lenL
  have right := (sz pool memP).trans lenP
  have diff : l.account.key ≠ pool.account.key := by
    intro eq
    rw [eq,right] at left
    contradiction
  have endL := out.ledger.bytes.fits
  have endP := out.shard.bytes.fits
  rw [lenL] at endL
  rw [lenP] at endP
  obtain ⟨ptrL,ptrP⟩ := addresses h atPtr ok out
  refine ⟨Nat.le_trans low out.ledger.above,Nat.le_trans low out.shard.above,endL,endP,?_⟩
  have sep := D.apart _ _ right (by rw [left];decide) diff
  rw [left,← ptrL,← ptrP] at sep
  exact sep

end Program.LaneCashPair
