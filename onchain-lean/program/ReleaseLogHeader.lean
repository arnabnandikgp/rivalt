import ReleaseBuffer

namespace Program.ReleaseLogHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage OwnerEvents EventBuffer FundBuffer
open ReleaseBuffer

/-! The first 87 bytes contain the discriminator, schema, collateral
domain, market, shard, position and incremented record revision. -/
def header (r : Ptr) : SolanaM Ptr := do
  let p ← beginEvent
  let e := p+16
  memcpy (e+9) (r+42) 32
  memcpy (e+41) (r+75) 6
  memcpy (e+47) (r+10) 32
  (do storeU64 e 79 (← loadU64 r 108))
  storeU64 p 0 e
  return p

def bytes (rec : Raw) :=
  startBytes ++ field rec 42 32 ++ field rec 75 6 ++ field rec 10 32 ++ field rec 108 8

variable {s t : SvmState} {r p : Ptr} {rec : Raw}

theorem built (h : Source s r rec.data) (sz : rec.data.length = 124)
    (space : 256 ≤ s.stackSp.toNat) :
    let p := s.stackSp-256
    ∃ t v, header r s = .ok p t ∧ Prefix 256 s t p (descriptor p v ++ bytes rec) 87 := by
  obtain ⟨s0,head,op,len,b0⟩ := start space
  obtain ⟨s1,o1,b1⟩ := b0.field h 42 32 (by omega)
  obtain ⟨s2,o2,b2⟩ := b1.field h 75 6 (by omega)
  obtain ⟨s3,o3,b3⟩ := b2.field h 10 32 (by omega)
  obtain ⟨s4,o4,b4⟩ := b3.word h 108 (by omega)
  have pre : Prefix 256 s s4 (s.stackSp-256) (head ++ bytes rec) 87 := by
    simp only [bytes,field,List.append_assoc]
    simp only [List.append_assoc] at b4
    exact b4
  obtain ⟨t,v,o5,b5⟩ := address pre len
  refine ⟨t,v,?_,b5⟩
  unfold header
  refine (bind_ok_iff ..).mpr ⟨_,_,op,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,o5,rfl⟩

theorem depth (op : header r s = .ok p t) : t.stackSp = p := by
  unfold header at op
  obtain ⟨b,u,first,rest⟩ := (bind_ok_iff ..).mp op
  have lev : u.stackSp = b := by
    obtain ⟨q,w,alloc,next⟩ := (bind_ok_iff ..).mp first
    obtain ⟨_,rfl⟩ := (stackAlloc_ok_iff ..).mp alloc
    cases next
    rfl
  obtain ⟨⟨⟩,s1,o1,r1⟩ := (bind_ok_iff ..).mp rest
  obtain ⟨⟨⟩,s2,o2,r2⟩ := (bind_ok_iff ..).mp r1
  obtain ⟨⟨⟩,s3,o3,r3⟩ := (bind_ok_iff ..).mp r2
  have last : s3.stackSp = b := (CollectLogLevel.copy _ _ _ _ _ _ o3).trans
    ((CollectLogLevel.copy _ _ _ _ _ _ o2).trans ((CollectLogLevel.copy _ _ _ _ _ _ o1).trans lev))
  cases r3
  exact last

end Program.ReleaseLogHeader
